import 'dart:convert';

import 'package:hive/hive.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqlite_api.dart';

import 'auth_repository.dart';
import 'history_point.dart';
import 'portfolio.dart';
import 'price_repository.dart';

/// The SQLite database on the phone: a copy of what the server sent, so the
/// app opens and shows the account, the portfolio, the last prices and the
/// charts without internet. The server stays the source of truth; this is
/// rewritten every time fresh data arrives.
///
/// Tables:
/// - `profile`   the signed-in user (one row)
/// - `holdings`  each account's portfolio, one row per holding
/// - `sync_state` accounts with changes the server has not got yet
/// - `snapshot`  the last live prices (one row, as the server sent them)
/// - `history`   daily and weekly prices per asset, for the charts
/// - `spark`     the small 30-day charts in the market list
///
/// The profile, holdings and snapshot are also kept in memory, because the
/// screens read them without waiting.
class LocalDb {
  LocalDb._(this.db);

  static const fileName = 'dahaby.db';
  static const _version = 1;

  final Database db;

  final _holdings = <String, List<Holding>>{};
  final _dirty = <String>{};
  User? _profile;
  String? _snapshot;

  late final HoldingsCache holdings = _SqlHoldings(this);
  late final ProfileCache profile = _SqlProfile(this);
  late final SnapshotCache snapshot = _SqlSnapshot(this);
  late final PriceArchive archive = _SqlArchive(this);

  /// Opens (or creates) the database in [dir] and loads what the screens
  /// need right away. Pass [inMemoryDatabasePath] as [dir] in tests.
  static Future<LocalDb> open(DatabaseFactory factory, String dir) async {
    final path = dir == inMemoryDatabasePath ? dir : p.join(dir, fileName);
    final db = await factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: _version,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: (db, _) => _create(db),
      ),
    );
    final local = LocalDb._(db);
    await local._load();
    return local;
  }

  static Future<void> _create(Database db) async {
    final batch = db.batch()
      ..execute('''
        CREATE TABLE profile (
          id        INTEGER PRIMARY KEY CHECK (id = 1),
          user_id   TEXT NOT NULL,
          email     TEXT NOT NULL,
          name      TEXT NOT NULL,
          is_admin  INTEGER NOT NULL DEFAULT 0,
          avatar    TEXT,
          gender    TEXT CHECK (gender IN ('m', 'f')),
          photo     BLOB,
          saved_at  TEXT NOT NULL
        )''')
      ..execute('''
        CREATE TABLE holdings (
          user_id       TEXT NOT NULL,
          id            TEXT NOT NULL,
          position      INTEGER NOT NULL,
          asset_id      TEXT NOT NULL,
          quantity      REAL NOT NULL CHECK (quantity > 0),
          buy_price_egp REAL,
          bought_on     TEXT,
          note          TEXT,
          PRIMARY KEY (user_id, id)
        )''')
      ..execute('''
        CREATE TABLE sync_state (
          user_id  TEXT PRIMARY KEY,
          dirty    INTEGER NOT NULL DEFAULT 0
        )''')
      ..execute('''
        CREATE TABLE snapshot (
          id        INTEGER PRIMARY KEY CHECK (id = 1),
          json      TEXT NOT NULL,
          saved_at  TEXT NOT NULL
        )''')
      ..execute('''
        CREATE TABLE history (
          asset_id  TEXT NOT NULL,
          series    TEXT NOT NULL CHECK (series IN ('daily', 'long')),
          date      TEXT NOT NULL,
          buy       REAL,
          sell      REAL,
          ref       REAL,
          PRIMARY KEY (asset_id, series, date)
        )''')
      ..execute('''
        CREATE TABLE spark (
          asset_id  TEXT PRIMARY KEY,
          vals      TEXT NOT NULL,
          saved_at  TEXT NOT NULL
        )''');
    await batch.commit(noResult: true);
  }

  Future<void> _load() async {
    for (final row in await db.query(
      'holdings',
      orderBy: 'user_id, position',
    )) {
      final h = Holding.fromJson({
        'id': row['id'],
        'assetId': row['asset_id'],
        'quantity': row['quantity'],
        'buyPriceEgp': row['buy_price_egp'],
        'boughtOn': row['bought_on'],
        'note': row['note'],
      });
      if (h != null) {
        (_holdings[row['user_id'] as String] ??= []).add(h);
      }
    }
    for (final row in await db.query('sync_state', where: 'dirty = 1')) {
      _dirty.add(row['user_id'] as String);
    }
    final profile = await db.query('profile', limit: 1);
    if (profile.isNotEmpty) _profile = _userFrom(profile.first);
    final snap = await db.query('snapshot', limit: 1);
    if (snap.isNotEmpty) _snapshot = snap.first['json'] as String?;
  }

  static User? _userFrom(Map<String, Object?> row) {
    final photo = row['photo'];
    return User.fromJson({
      'id': row['user_id'],
      'email': row['email'],
      'name': row['name'],
      'isAdmin': row['is_admin'] == 1,
      'avatar': row['avatar'],
      'gender': row['gender'],
      if (photo is List<int>) 'photo': base64Encode(photo),
    });
  }

  /// Brings over a portfolio the app saved in Hive before it had SQLite,
  /// once, so nobody loses holdings (or offline changes) on the update.
  Future<void> importHive(Box<String> box) async {
    if (_holdings.isNotEmpty) return;
    for (final key in box.keys.whereType<String>()) {
      if (!key.startsWith('holdings:')) continue;
      final userId = key.substring('holdings:'.length);
      final list = decodeHoldings(box.get(key));
      if (list.isEmpty) continue;
      await holdings.write(userId, list);
      if (box.get('dirty:$userId') != null) {
        await holdings.setDirty(userId, true);
      }
    }
  }

  Future<void> close() => db.close();

  static String _now() => DateTime.now().toUtc().toIso8601String();
}

class _SqlHoldings implements HoldingsCache {
  _SqlHoldings(this._l);
  final LocalDb _l;

  @override
  List<Holding> read(String userId) =>
      List.unmodifiable(_l._holdings[userId] ?? const []);

  @override
  Future<void> write(String userId, List<Holding> holdings) async {
    _l._holdings[userId] = [...holdings];
    await _l.db.transaction((tx) async {
      await tx.delete('holdings', where: 'user_id = ?', whereArgs: [userId]);
      final batch = tx.batch();
      for (final (i, h) in holdings.indexed) {
        final json = h.toJson();
        batch.insert('holdings', {
          'user_id': userId,
          'id': h.id,
          'position': i,
          'asset_id': h.assetId,
          'quantity': h.quantity,
          'buy_price_egp': h.buyPriceEgp,
          'bought_on': json['boughtOn'],
          'note': json['note'],
        });
      }
      await batch.commit(noResult: true);
    });
  }

  @override
  bool isDirty(String userId) => _l._dirty.contains(userId);

  @override
  Future<void> setDirty(String userId, bool dirty) async {
    if (dirty) {
      _l._dirty.add(userId);
    } else {
      _l._dirty.remove(userId);
    }
    await _l.db.insert('sync_state', {
      'user_id': userId,
      'dirty': dirty ? 1 : 0,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }
}

class _SqlProfile implements ProfileCache {
  _SqlProfile(this._l);
  final LocalDb _l;

  @override
  User? read() => _l._profile;

  @override
  Future<void> write(User? user) async {
    _l._profile = user;
    if (user == null) {
      await _l.db.delete('profile');
      return;
    }
    await _l.db.insert('profile', {
      'id': 1,
      'user_id': user.id,
      'email': user.email,
      'name': user.name,
      'is_admin': user.isAdmin ? 1 : 0,
      'avatar': user.avatar,
      'gender': user.gender,
      'photo': user.photo,
      'saved_at': LocalDb._now(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }
}

class _SqlSnapshot implements SnapshotCache {
  _SqlSnapshot(this._l);
  final LocalDb _l;

  @override
  String? read() => _l._snapshot;

  @override
  Future<void> write(String json) async {
    _l._snapshot = json;
    await _l.db.insert('snapshot', {
      'id': 1,
      'json': json,
      'saved_at': LocalDb._now(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }
}

class _SqlArchive implements PriceArchive {
  _SqlArchive(this._l);
  final LocalDb _l;

  static String _day(DateTime d) => d.toIso8601String().substring(0, 10);

  @override
  Future<void> saveHistory(
    String assetId,
    String series,
    List<HistoryPoint> points,
  ) async {
    if (points.isEmpty) return;
    final batch = _l.db.batch();
    for (final pt in points) {
      batch.insert('history', {
        'asset_id': assetId,
        'series': series,
        'date': _day(pt.date),
        'buy': pt.buy,
        'sell': pt.sell,
        'ref': pt.ref,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    await batch.commit(noResult: true);
  }

  @override
  Future<List<HistoryPoint>> history(
    String assetId,
    String series, {
    DateTime? from,
  }) async {
    final rows = await _l.db.query(
      'history',
      where: from == null
          ? 'asset_id = ? AND series = ?'
          : 'asset_id = ? AND series = ? AND date >= ?',
      whereArgs: [assetId, series, if (from != null) _day(from)],
      orderBy: 'date',
    );
    return [for (final r in rows) ?HistoryPoint.fromJson(r)];
  }

  @override
  Future<void> saveSpark(Map<String, List<double>> series) async {
    final now = LocalDb._now();
    await _l.db.transaction((tx) async {
      await tx.delete('spark');
      final batch = tx.batch();
      for (final e in series.entries) {
        batch.insert('spark', {
          'asset_id': e.key,
          'vals': jsonEncode(e.value),
          'saved_at': now,
        });
      }
      await batch.commit(noResult: true);
    });
  }

  @override
  Future<Map<String, List<double>>> spark() async {
    final out = <String, List<double>>{};
    for (final r in await _l.db.query('spark')) {
      final vals = jsonDecode(r['vals'] as String);
      if (vals is! List) continue;
      out[r['asset_id'] as String] = [
        for (final v in vals)
          if (v is num) v.toDouble(),
      ];
    }
    return out;
  }
}

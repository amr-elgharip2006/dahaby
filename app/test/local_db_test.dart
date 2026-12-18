import 'dart:io';
import 'dart:typed_data';

import 'package:dahaby/data/api.dart';
import 'package:dahaby/data/auth_repository.dart';
import 'package:dahaby/data/history_point.dart';
import 'package:dahaby/data/local_db.dart';
import 'package:dahaby/data/portfolio.dart';
import 'package:dahaby/data/price_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// A server that is never there: every request fails as if offline.
Dio _offline() => Dio(
  BaseOptions(
    baseUrl: 'http://127.0.0.1:1',
    connectTimeout: const Duration(seconds: 2),
  ),
);

void main() {
  sqfliteFfiInit();
  final factory = databaseFactoryFfi;
  late Directory dir;

  setUp(() async => dir = await Directory.systemTemp.createTemp('dahaby-db'));
  tearDown(() async => dir.delete(recursive: true));

  final gold = Holding(
    id: 'a1',
    assetId: 'gold21',
    quantity: 10,
    buyPriceEgp: 4000,
    boughtOn: DateTime(2026, 3, 1),
    note: 'شبكة',
  );
  const usd = Holding(id: 'b2', assetId: 'USD', quantity: 250);

  test('the portfolio and its sync mark survive closing the app', () async {
    var db = await LocalDb.open(factory, dir.path);
    await db.holdings.write('u1', [gold, usd]);
    await db.holdings.write('u2', [usd]);
    await db.holdings.setDirty('u1', true);
    await db.close();

    db = await LocalDb.open(factory, dir.path);
    expect(db.holdings.read('u1'), [gold, usd]);
    expect(db.holdings.read('u2'), [usd]);
    expect(db.holdings.isDirty('u1'), isTrue);
    expect(db.holdings.isDirty('u2'), isFalse);

    final rows = await db.db.rawQuery(
      'SELECT asset_id, quantity FROM holdings WHERE user_id = ? '
      'ORDER BY position',
      ['u1'],
    );
    expect(rows, [
      {'asset_id': 'gold21', 'quantity': 10.0},
      {'asset_id': 'USD', 'quantity': 250.0},
    ]);
    await db.close();
  });

  test('the profile, photo included, and the last prices are kept', () async {
    var db = await LocalDb.open(factory, dir.path);
    final mona = User(
      id: 'u9',
      email: 'mona@dahaby.test',
      name: 'منى',
      gender: 'f',
      photo: Uint8List.fromList([1, 2, 3]),
    );
    await db.profile.write(mona);
    await db.snapshot.write('{"assets":[]}');
    await db.close();

    db = await LocalDb.open(factory, dir.path);
    expect(db.profile.read(), mona);
    expect(db.snapshot.read(), '{"assets":[]}');
    await db.profile.write(null);
    expect(db.profile.read(), isNull);
    expect(await db.db.query('profile'), isEmpty);
    await db.close();
  });

  test('saved history is read back by date', () async {
    final db = await LocalDb.open(factory, dir.path);
    final points = [
      for (var d = 1; d <= 5; d++)
        HistoryPoint(date: DateTime(2026, 12, d), buy: 100.0 + d, sell: 99.0),
    ];
    await db.archive.saveHistory('gold21', 'daily', points);
    await db.archive.saveHistory('gold21', 'daily', points.sublist(3));
    expect(await db.archive.history('gold21', 'daily'), points);
    expect(
      await db.archive.history('gold21', 'daily', from: DateTime(2026, 12, 4)),
      points.sublist(3),
    );
    expect(await db.archive.history('gold21', 'long'), isEmpty);

    await db.archive.saveSpark({
      'gold21': [1, 2.5],
      'usd': [50],
    });
    expect(await db.archive.spark(), {
      'gold21': [1.0, 2.5],
      'usd': [50.0],
    });
    await db.close();
  });

  test(
    'offline, charts come from the phone, and fail with nothing saved',
    () async {
      final db = await LocalDb.open(factory, dir.path);
      final repo = PriceRepository(
        cache: db.snapshot,
        archive: db.archive,
        dio: _offline(),
      );
      await expectLater(repo.history('gold21', days: 30), throwsA(anything));

      final today = DateTime.now();
      final day = DateTime(today.year, today.month, today.day);
      await db.archive.saveHistory('gold21', 'daily', [
        HistoryPoint(date: day.subtract(const Duration(days: 40)), sell: 1),
        HistoryPoint(date: day.subtract(const Duration(days: 2)), sell: 2),
      ]);
      await db.archive.saveSpark({
        'gold21': [1, 2],
      });
      final got = await repo.history('gold21', days: 30);
      expect(got.map((p) => p.sell), [2.0]);
      expect(await repo.spark(), {
        'gold21': [1.0, 2.0],
      });
      await db.close();
    },
  );

  test('offline, the app opens signed in with the saved profile', () async {
    final db = await LocalDb.open(factory, dir.path);
    const sara = User(id: 'u2', email: 'sara@dahaby.test', name: 'سارة');
    await db.profile.write(sara);
    final tokens = MemoryTokenStore()..token = 'old-token';
    final auth = AuthRepository(_offline(), tokens, profile: db.profile);
    expect(await auth.current(), sara);

    await auth.logout();
    expect(db.profile.read(), isNull);
    await db.close();
  });

  test('a portfolio saved in Hive before the update moves over once', () async {
    Hive.init(dir.path);
    final box = await Hive.openBox<String>('portfolio');
    await box.put('holdings:u1', encodeHoldings([gold]));
    await box.put('dirty:u1', '1');

    var db = await LocalDb.open(factory, dir.path);
    await db.importHive(box);
    expect(db.holdings.read('u1'), [gold]);
    expect(db.holdings.isDirty('u1'), isTrue);

    await db.holdings.write('u1', [usd]);
    await db.close();
    db = await LocalDb.open(factory, dir.path);
    await db.importHive(box); // already has data: leaves it alone
    expect(db.holdings.read('u1'), [usd]);
    await db.close();
    await Hive.close();
  });

  test('the synced portfolio keeps offline changes in SQLite', () async {
    final db = await LocalDb.open(factory, dir.path);
    final store = SyncedPortfolioStore(db.holdings, _offline())
      ..useAccount('u1');
    await store.write([gold]);
    expect(db.holdings.isDirty('u1'), isTrue);
    expect(await store.sync(), [gold]);
    await db.close();
  });
}

String appVersion = '';

const String backendUrl = String.fromEnvironment(
  'BACKEND_URL',
  defaultValue: 'http://localhost:8080',
);

Uri get pricesSocketUri {
  final base = Uri.parse(backendUrl);
  return base.replace(
    scheme: base.scheme == 'https' ? 'wss' : 'ws',
    path: '/ws',
  );
}

const String appKey = String.fromEnvironment('APP_KEY');

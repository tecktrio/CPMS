# Cyan CPMS

## Web build

Build the browser app for the subdomain root from `Mobile App`:

```sh
flutter pub get
flutter build web --base-href / --pwa-strategy=none
```

Upload the contents of `build/web` to the document root of `cpms.bigburry.com`.
Open [cpms.bigburry.com](https://cpms.bigburry.com/) directly.

### Select the backend at runtime

Edit `web/env.js` for development or `build/web/env.js` after building. For an
existing deployment, update the hosted `env.js` and refresh the page. The file
is public and should contain only API origins and the selected mode.

- `mode: 'remote'` is the default and selects `remoteApiOrigin`. It starts
  with the existing CPMS API address. For production, set it to the backend's
  HTTPS origin once available.
- `mode: 'local'` selects `localApiOrigin`, which defaults to
  `http://127.0.0.1:3000`. Change this if the local backend runs elsewhere.
- An empty selected origin uses the web app's origin. An HTTPS web page also
  uses its own origin when the configured API only supports HTTP. In that
  setup, the host must proxy `/api/v1/` and `/uploads/` to the backend.

Set origins without `/api/v1`. `--dart-define=SERVER_HOST=...` takes precedence
over `env.js` when supplied.

### Production API routing on Apache

If the hosting provider supports reverse proxies, have it add these directives
to the HTTPS virtual host for `cpms.bigburry.com`. Replace `api.example.com`
with the HTTPS hostname of the existing CPMS backend. The directives require
`mod_proxy`, `mod_proxy_http`, and `mod_ssl` and belong in the virtual host
configuration. Leave the Flutter files at the document root.

```apache
SSLProxyEngine On
SSLProxyVerify require
SSLProxyCheckPeerName On
# Configure SSLProxyCACertificateFile or SSLProxyCACertificatePath for the
# upstream certificate's trusted CA using the host's trust store.
ProxyPass        "/api/v1/" "https://api.example.com/api/v1/"
ProxyPassReverse "/api/v1/" "https://api.example.com/api/v1/"
ProxyPass        "/uploads/" "https://api.example.com/uploads/"
ProxyPassReverse "/uploads/" "https://api.example.com/uploads/"
```

Once the host applies the configuration, `/api/v1/health` should return HTTP 200
with a JSON response. An empty sign-in request should reach the backend and
return its JSON validation error. If the plan supports static hosting only,
deploy an HTTPS endpoint in front of the existing backend and set
`remoteApiOrigin` in the hosted `env.js`.

To serve the app from NestJS at `/app/`, build into a separate output folder
from `Mobile App`:

```sh
flutter build web --base-href /app/ --pwa-strategy=none --output build/web-nest
```

Set `remoteApiOrigin` to an empty string in `build/web-nest/env.js` to use the
NestJS server's own origin.

Then run these commands from `Server` with your usual CPMS backend configuration:

```sh
npm ci
npm run build
CPMS_WEB_DIR="$(cd '../Mobile App/build/web-nest' && pwd)" npm run start:prod
```

Open [http://localhost:3000/app/](http://localhost:3000/app/) and use your CPMS
account. The browser connects to `/api/v1` on the same origin. For deployment,
serve `/app/`, `/api/v1/`, and `/uploads/` through the same HTTPS origin.

To run the Flutter development server against a local CPMS API, use:

```sh
flutter run -d chrome --dart-define=SERVER_HOST=http://localhost:3000
```

`SERVER_HOST` also works at build time for separate frontend and API hosts.
Provide the API origin without `/api/v1`, use HTTPS for the API when the web app
uses HTTPS, and allow the web app's origin in the API's CORS configuration.

To preview the compiled build, run `node scripts/preview-web.cjs` from `Server`.
Open [http://127.0.0.1:8765/](http://127.0.0.1:8765/). The browser connects
directly to the API selected in `build/web/env.js`. Set `CPMS_PREVIEW_PORT=3000`
to serve the preview on port 3000. Set `CPMS_API_ORIGIN` only when you want the
preview server to proxy API requests.

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

const express = require('express');
const http = require('node:http');
const https = require('node:https');
const path = require('node:path');

const app = express();
const webDir = path.resolve(__dirname, '../../Mobile App/build/web');

function configureApiProxy(apiOrigin) {
  const origin = new URL(apiOrigin);
  if (!['http:', 'https:'].includes(origin.protocol) || origin.href !== `${origin.origin}/`) {
    throw new Error('CPMS_API_ORIGIN must be an HTTP or HTTPS origin.');
  }

  const transport = origin.protocol === 'https:' ? https : http;

  app.use(['/api/v1', '/uploads'], (request, response) => {
    const headers = { ...request.headers, host: origin.host };
    delete headers.connection;
    delete headers['transfer-encoding'];

    const upstream = transport.request(origin, {
      method: request.method,
      path: request.originalUrl,
      headers,
      timeout: 60000,
    }, (result) => {
      delete result.headers.connection;
      response.writeHead(result.statusCode, result.headers);
      result.on('error', (error) => response.destroy(error));
      result.pipe(response);
    });

    upstream.on('timeout', () => upstream.destroy(new Error('CPMS API timed out')));
    upstream.on('error', () => {
      if (!response.headersSent) {
        response.status(502).json({ message: 'Cannot reach the CPMS API.' });
      } else {
        response.destroy();
      }
    });
    response.on('close', () => upstream.destroy());
    request.pipe(upstream);
  });
  app.get('/env.js', (_request, response) => {
    response.type('application/javascript').send("window.cpmsEnv = { mode: 'remote', remoteApiOrigin: '' };");
  });
}

if (process.env.CPMS_API_ORIGIN) {
  configureApiProxy(process.env.CPMS_API_ORIGIN);
}
app.use(express.static(webDir));

const port = Number(process.env.CPMS_PREVIEW_PORT || 8765);
app.listen(port, '127.0.0.1', () => {
  console.log(`CPMS web preview at http://127.0.0.1:${port}/`);
});

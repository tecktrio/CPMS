{{flutter_js}}
{{flutter_build_config}}

// Use CanvasKit CPU rendering by default to avoid Chrome WebGL2 / ANGLE
// shader compilation failures (e.g. BoxShadow blur shaders on macOS Chrome).
// Pass ?webgl=1 in the URL to opt back into WebGL2 hardware shaders.
const params = new URLSearchParams(window.location.search);
const forceWebgl = params.get('webgl') === '1';

const startup = document.getElementById('cpms-startup');
const startupTimeout = setTimeout(() => {
  if (startup) startup.textContent = 'Cyan CPMS is taking longer than expected to load. Try refreshing the page.';
}, 20000);
window.addEventListener('flutter-first-frame', () => {
  clearTimeout(startupTimeout);
  startup?.remove();
}, { once: true });

const config = {
  renderer: 'canvaskit',
  canvasKitBaseUrl: new URL('canvaskit/', document.baseURI).href,
  canvasKitForceCpuOnly: !forceWebgl,
};

_flutter.loader.load({
  config,
  onEntrypointLoaded: async (initializer) => {
    try {
      const runner = await initializer.initializeEngine(config);
      await runner.runApp();
    } catch (error) {
      showStartupError(error);
    }
  },
}).catch(showStartupError);

function showStartupError(error) {
  clearTimeout(startupTimeout);
  console.error('Cyan CPMS startup failed', error);
  if (startup) startup.textContent = 'Cyan CPMS could not start. Refresh the page and try again.';
}

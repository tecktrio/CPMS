{{flutter_js}}
{{flutter_build_config}}

// Prefer hardware graphics when the browser offers reliable WebGL2.
// CPU remains an explicit fallback for drivers with shader problems.
const params = new URLSearchParams(window.location.search);
const forceCpu = params.get('cpu') === '1';
const forceWebgl = params.get('webgl') === '1';
function hasHardwareWebgl() {
  try {
    const canvas = document.createElement('canvas');
    const gl = canvas.getContext('webgl2', { failIfMajorPerformanceCaveat: true });
    if (!gl) return false;
    const info = gl.getExtension('WEBGL_debug_renderer_info');
    const renderer = info ? String(gl.getParameter(info.UNMASKED_RENDERER_WEBGL)) : '';
    const accelerated = !/swiftshader|software|llvmpipe/i.test(renderer);
    return accelerated;
  } catch (_) { return false; }
}
const useHardware = !forceCpu && (forceWebgl || hasHardwareWebgl());
let firstFrame = false;

const startup = document.getElementById('cpms-startup');
const startupTimeout = setTimeout(() => {
  if (startup) startup.textContent = 'Food Op is taking longer than expected to load. Try refreshing the page.';
}, 20000);
window.addEventListener('flutter-first-frame', () => {
  firstFrame = true;
  clearTimeout(startupTimeout);
  startup?.remove();
}, { once: true });

const config = {
  renderer: 'canvaskit',
  canvasKitBaseUrl: new URL('canvaskit/', document.baseURI).href,
  canvasKitForceCpuOnly: !useHardware,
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
  console.error('Food Op startup failed', error);
  if (useHardware && !firstFrame && !forceCpu) {
    const fallback = new URL(window.location.href);
    fallback.searchParams.set('cpu', '1');
    fallback.searchParams.delete('webgl');
    window.location.replace(fallback.href);
    return;
  }
  if (startup) startup.textContent = 'Food Op could not start. Refresh the page and try again.';
}

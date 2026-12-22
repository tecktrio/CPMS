import 'dart:js_interop';

@JS('cpmsEnv')
external _WebEnvironment? get _environment;

extension type _WebEnvironment(JSObject _) implements JSObject {
  external JSString? get mode;
  external JSString? get remoteApiOrigin;
  external JSString? get localApiOrigin;
}

String? get webApiOrigin {
  final environment = _environment;
  final origin = environment?.mode?.toDart == 'local'
      ? environment?.localApiOrigin
      : environment?.remoteApiOrigin;
  return origin?.toDart;
}

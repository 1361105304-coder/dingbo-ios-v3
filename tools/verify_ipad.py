"""Validate the built universal app and ReplayKit extension before packaging."""
import pathlib, plistlib, sys

app = pathlib.Path(sys.argv[1])
extension = app / "PlugIns/DingBoBroadcast.appex"
main = plistlib.loads((app / "Info.plist").read_bytes())
ext = plistlib.loads((extension / "Info.plist").read_bytes())
for name, metadata in (("main app", main), ("ReplayKit extension", ext)):
    assert {1, 2} <= set(metadata.get("UIDeviceFamily", [])), f"{name}: missing iPhone/iPad device family"
    assert metadata["CFBundleShortVersionString"] == "3.2.3", f"{name}: wrong version"
    assert str(metadata["CFBundleVersion"]) == "13", f"{name}: wrong build"
assert ext["CFBundleIdentifier"].startswith(main["CFBundleIdentifier"] + ".")
assert set(main["UISupportedInterfaceOrientations~ipad"]) == {
    "UIInterfaceOrientationPortrait", "UIInterfaceOrientationPortraitUpsideDown",
    "UIInterfaceOrientationLandscapeLeft", "UIInterfaceOrientationLandscapeRight",
}
assert ext["NSExtension"]["NSExtensionPointIdentifier"] == "com.apple.broadcast-services-upload"
print("Universal app and ReplayKit extension metadata verified.")

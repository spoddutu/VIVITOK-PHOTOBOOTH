#!/usr/bin/env python3
"""Generate PhotoBoothApp.xcodeproj for Phase 1 sources."""
from pathlib import Path
import hashlib

ROOT = Path(__file__).resolve().parents[1]
PROJECT_NAME = "PhotoBoothApp"
BUNDLE_ID = "com.vivitok.PhotoBoothApp"

SOURCES = [
    "App/PhotoBoothApp.swift",
    "App/KioskSettings.swift",
    "App/BoothInterfaceOrientation.swift",
    "Models/BoothState.swift",
    "Models/EventConfig.swift",
    "Models/EventManifest.swift",
    "Models/CaptureSession.swift",
    "Models/SessionCaptureRound.swift",
    "Models/StickerPlacement.swift",
    "Models/BoothViewModel.swift",
    "Models/EventSetupDraft.swift",
    "Models/EventSetupViewModel.swift",
    "Models/EditReviewPhase.swift",
    "Camera/CameraManager.swift",
    "Media/ClipCaptureConfiguration.swift",
    "Media/AnimatedMediaProcessor.swift",
    "Camera/CameraRotationAngleProviding.swift",
    "Camera/BoothOrientationNotifications.swift",
    "Camera/CameraPreviewView.swift",
    "Camera/SimulatorCameraPlaceholderView.swift",
    "Vision/SafeFrameGeometry.swift",
    "Vision/VisionCaptureMonitor.swift",
    "Audio/VoiceIntent.swift",
    "Audio/VoiceParseContext.swift",
    "Audio/VoiceCommandParser.swift",
    "Audio/VoiceListeningDisplayStatus.swift",
    "Audio/AudioSessionConfigurator.swift",
    "Audio/PromptSpeaker.swift",
    "Audio/SpeechRecognitionCoordinator.swift",
    "Audio/VoiceSessionController.swift",
    "Reviews/SessionReview.swift",
    "Reviews/ReviewStore.swift",
    "Reviews/QRCodeGenerator.swift",
    "App/AdminPinStore.swift",
    "Templates/TemplateLoader.swift",
    "Templates/TemplateCompositor.swift",
    "Templates/EventManifestLoader.swift",
    "Templates/TemplateNaming.swift",
    "Templates/BoothContentPaths.swift",
    "Templates/BoothContentSeeder.swift",
    "Templates/PoseAssetLoader.swift",
    "Templates/StickerAssetLoader.swift",
    "Templates/LayoutPresetLibrary.swift",
    "Templates/EventManifestWriter.swift",
    "Templates/EventAssetImporter.swift",
    "Templates/BoothContentIndexer.swift",
    "Templates/EventSetupPersistence.swift",
    "Templates/EventTemplateAssetPruner.swift",
    "Templates/EventPoseStickerAssetPruner.swift",
    "Templates/EventPendingImportFiles.swift",
    "Templates/BoothEventDeletion.swift",
    "Editor/StyleProvider.swift",
    "Editor/EditorAdjustments.swift",
    "Editor/CoreImageStyleProvider.swift",
    "Editor/CoreMLStyleProvider.swift",
    "Editor/CloudStyleProvider.swift",
    "Editor/ImageEditorEngine.swift",
    "Editor/EditorCropMath.swift",
    "Editor/StyleCatalog.swift",
    "Printing/SilentPrintManager.swift",
    "Sharing/UploadManifest.swift",
    "Sharing/ObjectStorageConfig.swift",
    "Sharing/S3CompatibleUploader.swift",
    "Sharing/OfflineQueueStore.swift",
    "Sharing/SessionUploader.swift",
    "Sharing/SessionShareCoordinator.swift",
    "Views/AttractView.swift",
    "Views/SessionSetupView.swift",
    "Views/PoseInspirationView.swift",
    "Views/RoundCompleteView.swift",
    "Views/LiveCaptureView.swift",
    "Views/EditReviewView.swift",
    "Views/AnimatedReviewView.swift",
    "Views/CompositeStickerDecoratingView.swift",
    "Views/SlotCameraStyleEditView.swift",
    "Views/ShareView.swift",
    "Views/FeedbackView.swift",
    "Views/BoothRootView.swift",
    "Views/SafeFrameGuide.swift",
    "Views/AdminPinView.swift",
    "Views/AdminShellView.swift",
    "Views/EventSetupRootView.swift",
    "Views/EventSetupWizardView.swift",
    "Views/EventSetupStepViews.swift",
    "Views/EventSetupTemplateEditorSheet.swift",
    "Views/BoothOverlayDocumentPicker.swift",
    "Views/ListeningStatusPill.swift",
]

TEST_SOURCES = [
    "../PhotoBoothAppTests/VoiceCommandParserTests.swift",
    "../PhotoBoothAppTests/TemplateNamingTests.swift",
    "../PhotoBoothAppTests/LayoutPresetLibraryTests.swift",
    "../PhotoBoothAppTests/BoothContentIndexerTests.swift",
    "../PhotoBoothAppTests/EventTemplateAssetPrunerTests.swift",
    "../PhotoBoothAppTests/EventPoseStickerAssetPrunerTests.swift",
    "../PhotoBoothAppTests/BoothEventDeletionTests.swift",
    "../PhotoBoothAppTests/AnimatedCaptureModesTests.swift",
]

RESOURCES = [
    "Resources/Assets.xcassets",
    "Templates/Resources/grid_4x6_sample.json",
    "Templates/Resources/single_4x6_sample.json",
    "Templates/Resources/single_4x6_template1.json",
    "Templates/Resources/single_4x6_template2.json",
    "Templates/Resources/strip_2x6_preset.json",
    "Templates/Resources/sample_overlay.png",
    "Templates/Resources/single_4x6-template1.png",
    "Templates/Resources/single_4x6-template2.png",
    "Templates/Resources/sample_event_manifest.json",
    "Templates/Resources/demo_event_manifest.json",
    "Templates/Resources/pose_peace.png",
    "Templates/Resources/pose_wink.png",
    "Templates/Resources/sticker_heart.png",
    "Templates/Resources/sticker_star.png",
]


def uid(seed: str) -> str:
    return hashlib.md5(seed.encode()).hexdigest()[:24].upper()


def main() -> None:
    proj_dir = ROOT / f"{PROJECT_NAME}.xcodeproj"
    if proj_dir.is_file():
        proj_dir.unlink()
    proj_dir.mkdir(parents=True, exist_ok=True)

    target = uid("target")
    project = uid("project")
    main_group = uid("maingroup")
    products = uid("products")
    sources_phase = uid("sources")
    resources_phase = uid("resources")
    product_ref = uid("product")

    file_refs = {}
    build_files_swift = []
    build_files_res = []

    for s in SOURCES:
        fid = uid("file-" + s)
        bid = uid("build-" + s)
        file_refs[s] = fid
        build_files_swift.append((bid, fid, s))

    for r in RESOURCES:
        fid = uid("file-" + r)
        bid = uid("build-" + r)
        file_refs[r] = fid
        build_files_res.append((bid, fid, r))

    def pbx_file_reference(path, fid):
        name = Path(path).name
        if path.endswith(".xcassets"):
            return f'\t\t{fid} /* {name} */ = {{isa = PBXFileReference; lastKnownFileType = folder.assetcatalog; path = {name}; sourceTree = "<group>"; }};'
        if path.endswith(".plist"):
            return f'\t\t{fid} /* {name} */ = {{isa = PBXFileReference; lastKnownFileType = text.plist.xml; path = {name}; sourceTree = "<group>"; }};'
        if path.endswith(".json"):
            return f'\t\t{fid} /* {name} */ = {{isa = PBXFileReference; lastKnownFileType = text.json; path = {name}; sourceTree = "<group>"; }};'
        if path.endswith(".png"):
            return f'\t\t{fid} /* {name} */ = {{isa = PBXFileReference; lastKnownFileType = image.png; path = {name}; sourceTree = "<group>"; }};'
        if path.endswith(".jpeg") or path.endswith(".jpg"):
            return f'\t\t{fid} /* {name} */ = {{isa = PBXFileReference; lastKnownFileType = image.jpeg; path = {name}; sourceTree = "<group>"; }};'
        return f'\t\t{fid} /* {name} */ = {{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = {name}; sourceTree = "<group>"; }};'

    groups = {
        "App": [s for s in SOURCES if s.startswith("App/")],
        "Models": [s for s in SOURCES if s.startswith("Models/")],
        "Camera": [s for s in SOURCES if s.startswith("Camera/")],
        "Media": [s for s in SOURCES if s.startswith("Media/")],
        "Vision": [s for s in SOURCES if s.startswith("Vision/")],
        "Audio": [s for s in SOURCES if s.startswith("Audio/")],
        "Reviews": [s for s in SOURCES if s.startswith("Reviews/")],
        "Templates": [s for s in SOURCES if s.startswith("Templates/")],
        "Editor": [s for s in SOURCES if s.startswith("Editor/")],
        "Printing": [s for s in SOURCES if s.startswith("Printing/")],
        "Sharing": [s for s in SOURCES if s.startswith("Sharing/")],
        "Views": [s for s in SOURCES if s.startswith("Views/")],
        "Resources": [r for r in RESOURCES if r.startswith("Resources/")],
        "TemplateResources": [r for r in RESOURCES if r.startswith("Templates/Resources")],
    }
    group_ids = {name: uid("group-" + name) for name in groups}

    lines = []
    lines.append("// !$*UTF8*$!")
    lines.append("{")
    lines.append("\tarchiveVersion = 1;")
    lines.append("\tclasses = {};")
    lines.append("\tobjectVersion = 56;")
    lines.append("\tobjects = {")

    lines.append("\n/* Begin PBXBuildFile section */")
    for bid, fid, path in build_files_swift + build_files_res:
        name = Path(path).name
        phase = "Sources" if path.endswith(".swift") else "Resources"
        lines.append(
            f"\t\t{bid} /* {name} in {phase} */ = {{isa = PBXBuildFile; fileRef = {fid} /* {name} */; }};"
        )
    lines.append("/* End PBXBuildFile section */\n")

    lines.append("/* Begin PBXFileReference section */")
    lines.append(f"\t\t{product_ref} /* {PROJECT_NAME}.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = {PROJECT_NAME}.app; sourceTree = BUILT_PRODUCTS_DIR; }};")
    for path, fid in file_refs.items():
        lines.append(pbx_file_reference(path, fid))
    lines.append("/* End PBXFileReference section */\n")

    lines.append("/* Begin PBXFrameworksBuildPhase section */")
    lines.append(f"\t\t{uid('frameworks')} /* Frameworks */ = {{")
    lines.append("\t\t\tisa = PBXFrameworksBuildPhase;")
    lines.append("\t\t\tbuildActionMask = 2147483647;")
    lines.append("\t\t\tfiles = (")
    lines.append("\t\t\t);")
    lines.append("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
    lines.append("\t\t};")
    lines.append("/* End PBXFrameworksBuildPhase section */\n")

    def group_block(gid, name, children_paths, path=None):
        child_lines = []
        for p in children_paths:
            child_lines.append(f"\t\t\t\t{file_refs[p]} /* {Path(p).name} */,")
        path_line = f'\n\t\t\tpath = {path};' if path else ""
        return (
            f"\t\t{gid} /* {name} */ = {{\n\t\t\tisa = PBXGroup;\n\t\t\tchildren = (\n"
            + "\n".join(child_lines)
            + f"\n\t\t\t);{path_line}\n\t\t\tsourceTree = \"<group>\";\n\t\t}};"
        )

    lines.append("/* Begin PBXGroup section */")
    lines.append(f"\t\t{products} /* Products */ = {{")
    lines.append("\t\t\tisa = PBXGroup;")
    lines.append("\t\t\tchildren = (")
    lines.append(f"\t\t\t\t{product_ref} /* {PROJECT_NAME}.app */,")
    lines.append("\t\t\t);")
    lines.append("\t\t\tname = Products;")
    lines.append("\t\t\tsourceTree = \"<group>\";")
    lines.append("\t\t};")

    for gname, paths in groups.items():
        if gname == "TemplateResources":
            lines.append(group_block(group_ids[gname], "Resources", paths, path="Resources"))
        elif gname in ("App", "Models", "Camera", "Media", "Vision", "Audio", "Reviews", "Editor", "Printing", "Sharing", "Views"):
            lines.append(group_block(group_ids[gname], gname, paths, path=gname))
        elif gname == "Templates":
            tpl_swift = paths
            tr = group_ids["TemplateResources"]
            child = [f"\t\t\t\t{file_refs[p]} /* {Path(p).name} */," for p in tpl_swift]
            lines.append(
                f"\t\t{group_ids['Templates']} /* Templates */ = {{\n\t\t\tisa = PBXGroup;\n\t\t\tchildren = (\n"
                + "\n".join(child)
                + f"\n\t\t\t\t{tr} /* Resources */,\n\t\t\t);\n\t\t\tpath = Templates;\n\t\t\tsourceTree = \"<group>\";\n\t\t}};"
            )
        elif gname == "Resources":
            lines.append(group_block(group_ids[gname], "Resources", paths, path="Resources"))

    lines.append(f"\t\t{main_group} = {{")
    lines.append("\t\t\tisa = PBXGroup;")
    lines.append("\t\t\tchildren = (")
    for g in ["App", "Models", "Camera", "Media", "Vision", "Audio", "Reviews", "Templates", "Editor", "Printing", "Sharing", "Views", "Resources", "Products"]:
        if g == "Products":
            lines.append(f"\t\t\t\t{products} /* Products */,")
        else:
            lines.append(f"\t\t\t\t{group_ids[g]} /* {g} */,")
    lines.append("\t\t\t);")
    lines.append(f"\t\t\tsourceTree = \"<group>\";")
    lines.append("\t\t};")
    lines.append("/* End PBXGroup section */\n")

    lines.append("/* Begin PBXNativeTarget section */")
    lines.append(f"\t\t{target} /* {PROJECT_NAME} */ = {{")
    lines.append("\t\t\tisa = PBXNativeTarget;")
    lines.append(f"\t\t\tbuildConfigurationList = {uid('targetCfgList')} /* Build configuration list for PBXNativeTarget \"{PROJECT_NAME}\" */;")
    lines.append("\t\t\tbuildPhases = (")
    lines.append(f"\t\t\t\t{sources_phase} /* Sources */,")
    lines.append(f"\t\t\t\t{uid('frameworks')} /* Frameworks */,")
    lines.append(f"\t\t\t\t{resources_phase} /* Resources */,")
    lines.append("\t\t\t);")
    lines.append("\t\t\tbuildRules = ();")
    lines.append("\t\t\tdependencies = ();")
    lines.append(f"\t\t\tname = {PROJECT_NAME};")
    lines.append(f"\t\t\tproductName = {PROJECT_NAME};")
    lines.append(f"\t\t\tproductReference = {product_ref} /* {PROJECT_NAME}.app */;")
    lines.append("\t\t\tproductType = \"com.apple.product-type.application\";")
    lines.append("\t\t};")
    lines.append("/* End PBXNativeTarget section */\n")

    lines.append("/* Begin PBXProject section */")
    lines.append(f"\t\t{project} /* Project object */ = {{")
    lines.append("\t\t\tisa = PBXProject;")
    lines.append(f"\t\t\tattributes = {{ LastUpgradeCheck = 1500; ORGANIZATIONNAME = VIVITOK; }};")
    lines.append(f"\t\t\tbuildConfigurationList = {uid('projCfgList')} /* Build configuration list for PBXProject \"{PROJECT_NAME}\" */;")
    lines.append("\t\t\tcompatibilityVersion = \"Xcode 14.0\";")
    lines.append("\t\t\tdevelopmentRegion = en;")
    lines.append("\t\t\thasScannedForEncodings = 0;")
    lines.append("\t\t\tknownRegions = (en, Base);")
    lines.append(f"\t\t\tmainGroup = {main_group};")
    lines.append(f"\t\t\tproductRefGroup = {products} /* Products */;")
    lines.append("\t\t\tprojectDirPath = \"\";")
    lines.append("\t\t\tprojectRoot = \"\";")
    lines.append("\t\t\ttargets = (")
    lines.append(f"\t\t\t\t{target} /* {PROJECT_NAME} */,")
    lines.append("\t\t\t);")
    lines.append("\t\t};")
    lines.append("/* End PBXProject section */\n")

    lines.append("/* Begin PBXResourcesBuildPhase section */")
    lines.append(f"\t\t{resources_phase} /* Resources */ = {{")
    lines.append("\t\t\tisa = PBXResourcesBuildPhase;")
    lines.append("\t\t\tbuildActionMask = 2147483647;")
    lines.append("\t\t\tfiles = (")
    for bid, fid, path in build_files_res:
        lines.append(f"\t\t\t\t{bid} /* {Path(path).name} in Resources */,")
    lines.append("\t\t\t);")
    lines.append("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
    lines.append("\t\t};")
    lines.append("/* End PBXResourcesBuildPhase section */\n")

    lines.append("/* Begin PBXSourcesBuildPhase section */")
    lines.append(f"\t\t{sources_phase} /* Sources */ = {{")
    lines.append("\t\t\tisa = PBXSourcesBuildPhase;")
    lines.append("\t\t\tbuildActionMask = 2147483647;")
    lines.append("\t\t\tfiles = (")
    for bid, fid, path in build_files_swift:
        lines.append(f"\t\t\t\t{bid} /* {Path(path).name} in Sources */,")
    lines.append("\t\t\t);")
    lines.append("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
    lines.append("\t\t};")
    lines.append("/* End PBXSourcesBuildPhase section */\n")

    debug_cfg = uid("debug")
    release_cfg = uid("release")
    proj_debug = uid("projdebug")
    proj_release = uid("projrelease")
    tgt_debug = uid("tgtdebug")
    tgt_release = uid("tgtrelease")

    def xcbuild_settings(debug: bool) -> str:
        opts = "YES" if debug else "NO"
        swift_opt = "-Onone" if debug else "-O"
        debug_line = "\t\t\t\tSWIFT_ACTIVE_COMPILATION_CONDITIONS = DEBUG;\n" if debug else ""
        return f"""\
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
\t\t\t\tALWAYS_SEARCH_USER_PATHS = NO;
\t\t\t\tCLANG_ENABLE_MODULES = YES;
\t\t\t\tCOPY_PHASE_STRIP = NO;
\t\t\t\tDEBUG_INFORMATION_FORMAT = dwarf;
\t\t\t\tENABLE_TESTABILITY = {opts};
\t\t\t\tGCC_DYNAMIC_NO_PIC = NO;
\t\t\t\tGCC_OPTIMIZATION_LEVEL = {"0" if debug else "s"};
\t\t\t\tIPHONEOS_DEPLOYMENT_TARGET = 17.0;
\t\t\t\tSDKROOT = iphoneos;
{debug_line}\t\t\t\tSWIFT_OPTIMIZATION_LEVEL = {swift_opt};
\t\t\t\tSWIFT_VERSION = 5.9;
\t\t\t}};
\t\t\tname = {"Debug" if debug else "Release"};"""

    def target_settings(debug: bool) -> str:
        return f"""\
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
\t\t\t\tASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;
\t\t\t\tCODE_SIGN_STYLE = Automatic;
\t\t\t\tCURRENT_PROJECT_VERSION = 1;
\t\t\t\tDEVELOPMENT_TEAM = "";
\t\t\t\tGENERATE_INFOPLIST_FILE = NO;
\t\t\t\tINFOPLIST_FILE = Resources/Info.plist;
\t\t\t\tLD_RUNPATH_SEARCH_PATHS = (
\t\t\t\t\t"$(inherited)",
\t\t\t\t\t"@executable_path/Frameworks",
\t\t\t\t);
\t\t\t\tMARKETING_VERSION = 1.0;
\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = {BUNDLE_ID};
\t\t\t\tPRODUCT_NAME = "$(TARGET_NAME)";
\t\t\t\tSUPPORTED_PLATFORMS = "iphoneos iphonesimulator";
\t\t\t\tSUPPORTS_MACCATALYST = NO;
\t\t\t\tTARGETED_DEVICE_FAMILY = 2;
\t\t\t}};
\t\t\tname = {"Debug" if debug else "Release"};"""

    lines.append("/* Begin XCBuildConfiguration section */")
    lines.append(f"\t\t{proj_debug} /* Debug */ = {{")
    lines.append(xcbuild_settings(True))
    lines.append("\t\t};")
    lines.append(f"\t\t{proj_release} /* Release */ = {{")
    lines.append(xcbuild_settings(False))
    lines.append("\t\t};")
    lines.append(f"\t\t{tgt_debug} /* Debug */ = {{")
    lines.append(target_settings(True))
    lines.append("\t\t};")
    lines.append(f"\t\t{tgt_release} /* Release */ = {{")
    lines.append(target_settings(False))
    lines.append("\t\t};")
    lines.append("/* End XCBuildConfiguration section */\n")

    lines.append("/* Begin XCConfigurationList section */")
    lines.append(f"\t\t{uid('projCfgList')} /* Build configuration list for PBXProject \"{PROJECT_NAME}\" */ = {{")
    lines.append("\t\t\tisa = XCConfigurationList;")
    lines.append("\t\t\tbuildConfigurations = (")
    lines.append(f"\t\t\t\t{proj_debug} /* Debug */,")
    lines.append(f"\t\t\t\t{proj_release} /* Release */,")
    lines.append("\t\t\t);")
    lines.append("\t\t\tdefaultConfigurationIsVisible = 0;")
    lines.append("\t\t\tdefaultConfigurationName = Release;")
    lines.append("\t\t};")
    lines.append(f"\t\t{uid('targetCfgList')} /* Build configuration list for PBXNativeTarget \"{PROJECT_NAME}\" */ = {{")
    lines.append("\t\t\tisa = XCConfigurationList;")
    lines.append("\t\t\tbuildConfigurations = (")
    lines.append(f"\t\t\t\t{tgt_debug} /* Debug */,")
    lines.append(f"\t\t\t\t{tgt_release} /* Release */,")
    lines.append("\t\t\t);")
    lines.append("\t\t\tdefaultConfigurationIsVisible = 0;")
    lines.append("\t\t\tdefaultConfigurationName = Release;")
    lines.append("\t\t};")
    lines.append("/* End XCConfigurationList section */")

    lines.append("\t};")
    lines.append(f"\trootObject = {project} /* Project object */;")
    lines.append("}")

    (proj_dir / "project.pbxproj").write_text("\n".join(lines))

    scheme_dir = proj_dir / "xcshareddata" / "xcschemes"
    scheme_dir.mkdir(parents=True, exist_ok=True)
    scheme_path = scheme_dir / f"{PROJECT_NAME}.xcscheme"
    scheme_path.write_text(
        f"""<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion = "1500" version = "1.7">
   <BuildAction parallelizeBuildables = "YES" buildImplicitDependencies = "YES">
      <BuildActionEntries>
         <BuildActionEntry buildForTesting = "YES" buildForRunning = "YES" buildForProfiling = "YES" buildForArchiving = "YES" buildForAnalyzing = "YES">
            <BuildableReference BuildableIdentifier = "primary" BlueprintIdentifier = "{target}" BuildableName = "{PROJECT_NAME}.app" BlueprintName = "{PROJECT_NAME}" ReferencedContainer = "container:{PROJECT_NAME}.xcodeproj"/>
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <LaunchAction buildConfiguration = "Debug" selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB" launchStyle = "0" useCustomWorkingDirectory = "NO" ignoresPersistentStateOnLaunch = "NO" debugDocumentVersioning = "YES" allowLocationSimulation = "YES">
      <BuildableProductRunnable runnableDebuggingMode = "0">
         <BuildableReference BuildableIdentifier = "primary" BlueprintIdentifier = "{target}" BuildableName = "{PROJECT_NAME}.app" BlueprintName = "{PROJECT_NAME}" ReferencedContainer = "container:{PROJECT_NAME}.xcodeproj"/>
      </BuildableProductRunnable>
   </LaunchAction>
</Scheme>
"""
    )
    print(f"Wrote {proj_dir / 'project.pbxproj'}")


if __name__ == "__main__":
    main()
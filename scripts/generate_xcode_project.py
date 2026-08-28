#!/usr/bin/env python3
"""Generate TrackRelayPlanner.xcodeproj — a multiplatform app (iOS + macOS)."""

from pathlib import Path
import os
import subprocess
import sys
import uuid

ROOT = Path(__file__).resolve().parents[1]
APP_DIR = ROOT / "TrackRelayPlanner"


def development_team() -> str:
    """Apple Developer Team ID to sign with, or "" for simulator-only builds.

    This file is regenerated from scratch, so a team selected in Xcode's
    Signing & Capabilities editor is wiped on the next run -- and the next
    device build then fails with "requires a development team". Read it from
    the environment or a gitignored file instead, so it survives regeneration
    without committing a personal team ID to the repo.

    Find yours with:
        security find-identity -v -p codesigning
        security find-certificate -c "<identity name>" -p | openssl x509 -noout -subject
    and use the OU= value.
    """
    from_env = os.environ.get("DEVELOPMENT_TEAM", "").strip()
    if from_env:
        return from_env

    team_file = ROOT / ".development-team"
    if team_file.exists():
        return team_file.read_text(encoding="utf-8").strip()

    return ""


DEVELOPMENT_TEAM = development_team()
TEST_DIR = ROOT / "TrackRelayPlannerTests"
PROJECT_DIR = ROOT / "TrackRelayPlanner.xcodeproj"

APP_SOURCES = sorted(APP_DIR.rglob("*.swift"))
TEST_SOURCES = sorted(TEST_DIR.rglob("*.swift"))


def uid() -> str:
    return uuid.uuid4().hex[:24].upper()


# Stable IDs for reproducibility
PROJECT_ID = "A10000000000000000000001"
TARGET_APP = "A10000000000000000000002"
TARGET_TEST = "A10000000000000000000003"
PRODUCT_APP = "A10000000000000000000004"
PRODUCT_TEST = "A10000000000000000000005"
MAIN_GROUP = "A10000000000000000000006"
APP_GROUP = "A10000000000000000000007"
TEST_GROUP = "A10000000000000000000008"
SOURCES_PHASE_APP = "A10000000000000000000009"
SOURCES_PHASE_TEST = "A1000000000000000000000A"
FRAMEWORKS_PHASE_APP = "A1000000000000000000000B"
FRAMEWORKS_PHASE_TEST = "A1000000000000000000000C"
RESOURCES_PHASE_APP = "A1000000000000000000000D"
CONFIG_LIST_PROJECT = "A1000000000000000000000E"
CONFIG_LIST_APP = "A1000000000000000000000F"
CONFIG_LIST_TEST = "A10000000000000000000010"
DEBUG_PROJECT = "A10000000000000000000011"
RELEASE_PROJECT = "A10000000000000000000012"
DEBUG_APP = "A10000000000000000000013"
RELEASE_APP = "A10000000000000000000014"
DEBUG_TEST = "A10000000000000000000015"
RELEASE_TEST = "A10000000000000000000016"
ASSETS_FILE = "A10000000000000000000017"
ASSETS_BUILD = "A10000000000000000000018"
PRODUCTS_GROUP = "A10000000000000000000019"
TARGET_DEPENDENCY = "A1000000000000000000001A"
CONTAINER_PROXY = "A1000000000000000000001B"


def pbx_file_ref(path: Path, file_id: str, base_dir: Path) -> str:
    rel = path.relative_to(base_dir).as_posix()
    return f"\t\t{file_id} /* {path.name} */ = {{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = \"{rel}\"; sourceTree = \"<group>\"; }};"


def pbx_build_file(file_id: str, build_id: str) -> str:
    return f"\t\t{build_id} /* {file_id} in Sources */ = {{isa = PBXBuildFile; fileRef = {file_id} /* source */; }};"


file_refs = {}
build_files = {}
build_entries_app = []
build_entries_test = []

for src in APP_SOURCES:
    fid = uid()
    bid = uid()
    file_refs[src] = fid
    build_files[src] = bid
    build_entries_app.append(f"\t\t\t\t{bid} /* {src.name} in Sources */,")

for src in TEST_SOURCES:
    fid = uid()
    bid = uid()
    file_refs[src] = fid
    build_files[src] = bid
    build_entries_test.append(f"\t\t\t\t{bid} /* {src.name} in Sources */,")

file_ref_lines = []
for src, fid in file_refs.items():
    base = APP_DIR if APP_DIR in src.parents or src.parent == APP_DIR else TEST_DIR
    file_ref_lines.append(pbx_file_ref(src, fid, base))

build_file_lines = []
for src, bid in build_files.items():
    fid = file_refs[src]
    build_file_lines.append(
        f"\t\t{bid} /* {src.name} in Sources */ = {{isa = PBXBuildFile; fileRef = {fid} /* {src.name} */; }};"
    )

assets_path = APP_DIR / "Assets.xcassets"
assets_path.mkdir(parents=True, exist_ok=True)
(assets_path / "Contents.json").write_text(
    '{"info":{"author":"xcode","version":1}}',
    encoding="utf-8",
)
(assets_path / "AccentColor.colorset").mkdir(exist_ok=True)
(assets_path / "AccentColor.colorset" / "Contents.json").write_text(
    '{"colors":[{"idiom":"universal"}],"info":{"author":"xcode","version":1}}',
    encoding="utf-8",
)

icon_script = ROOT / "scripts" / "generate_app_icon.py"
if icon_script.exists():
    subprocess.run([sys.executable, str(icon_script)], check=True)

pbxproj = f"""// !$*UTF8*$!
{{
\tarchiveVersion = 1;
\tclasses = {{
\t}};
\tobjectVersion = 56;
\tobjects = {{

/* Begin PBXBuildFile section */
\t\t{ASSETS_BUILD} /* Assets.xcassets in Resources */ = {{isa = PBXBuildFile; fileRef = {ASSETS_FILE} /* Assets.xcassets */; }};
{chr(10).join(build_file_lines)}
/* End PBXBuildFile section */

/* Begin PBXFileReference section */
\t\t{PRODUCT_APP} /* TrackRelayPlanner.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = TrackRelayPlanner.app; sourceTree = BUILT_PRODUCTS_DIR; }};
\t\t{PRODUCT_TEST} /* TrackRelayPlannerTests.xctest */ = {{isa = PBXFileReference; explicitFileType = wrapper.cfbundle; includeInIndex = 0; path = TrackRelayPlannerTests.xctest; sourceTree = BUILT_PRODUCTS_DIR; }};
\t\t{ASSETS_FILE} /* Assets.xcassets */ = {{isa = PBXFileReference; lastKnownFileType = folder.assetcatalog; path = Assets.xcassets; sourceTree = \"<group>\"; }};
{chr(10).join(file_ref_lines)}
/* End PBXFileReference section */

/* Begin PBXFrameworksBuildPhase section */
\t\t{FRAMEWORKS_PHASE_APP} /* Frameworks */ = {{
\t\t\tisa = PBXFrameworksBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
\t\t{FRAMEWORKS_PHASE_TEST} /* Frameworks */ = {{
\t\t\tisa = PBXFrameworksBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
/* End PBXFrameworksBuildPhase section */

/* Begin PBXGroup section */
\t\t{MAIN_GROUP} = {{
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
\t\t\t\t{APP_GROUP} /* TrackRelayPlanner */,
\t\t\t\t{TEST_GROUP} /* TrackRelayPlannerTests */,
\t\t\t\t{PRODUCTS_GROUP} /* Products */,
\t\t\t);
\t\t\tsourceTree = "<group>";
\t\t}};
\t\t{PRODUCTS_GROUP} /* Products */ = {{
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
\t\t\t\t{PRODUCT_APP} /* TrackRelayPlanner.app */,
\t\t\t\t{PRODUCT_TEST} /* TrackRelayPlannerTests.xctest */,
\t\t\t);
\t\t\tname = Products;
\t\t\tsourceTree = "<group>";
\t\t}};
\t\t{APP_GROUP} /* TrackRelayPlanner */ = {{
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
\t\t\t\t{ASSETS_FILE} /* Assets.xcassets */,
{chr(10).join(f"\t\t\t\t{file_refs[s]} /* {s.name} */," for s in APP_SOURCES)}
\t\t\t);
\t\t\tpath = TrackRelayPlanner;
\t\t\tsourceTree = "<group>";
\t\t}};
\t\t{TEST_GROUP} /* TrackRelayPlannerTests */ = {{
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
{chr(10).join(f"\t\t\t\t{file_refs[s]} /* {s.name} */," for s in TEST_SOURCES)}
\t\t\t);
\t\t\tpath = TrackRelayPlannerTests;
\t\t\tsourceTree = "<group>";
\t\t}};
/* End PBXGroup section */

/* Begin PBXNativeTarget section */
\t\t{TARGET_APP} /* TrackRelayPlanner */ = {{
\t\t\tisa = PBXNativeTarget;
\t\t\tbuildConfigurationList = {CONFIG_LIST_APP} /* Build configuration list for PBXNativeTarget "TrackRelayPlanner" */;
\t\t\tbuildPhases = (
\t\t\t\t{SOURCES_PHASE_APP} /* Sources */,
\t\t\t\t{FRAMEWORKS_PHASE_APP} /* Frameworks */,
\t\t\t\t{RESOURCES_PHASE_APP} /* Resources */,
\t\t\t);
\t\t\tbuildRules = (
\t\t\t);
\t\t\tdependencies = (
\t\t\t);
\t\t\tname = TrackRelayPlanner;
\t\t\tproductName = TrackRelayPlanner;
\t\t\tproductReference = {PRODUCT_APP} /* TrackRelayPlanner.app */;
\t\t\tproductType = "com.apple.product-type.application";
\t\t}};
\t\t{TARGET_TEST} /* TrackRelayPlannerTests */ = {{
\t\t\tisa = PBXNativeTarget;
\t\t\tbuildConfigurationList = {CONFIG_LIST_TEST} /* Build configuration list for PBXNativeTarget "TrackRelayPlannerTests" */;
\t\t\tbuildPhases = (
\t\t\t\t{SOURCES_PHASE_TEST} /* Sources */,
\t\t\t\t{FRAMEWORKS_PHASE_TEST} /* Frameworks */,
\t\t\t);
\t\t\tbuildRules = (
\t\t\t);
\t\t\tdependencies = (
\t\t\t\t{TARGET_DEPENDENCY} /* PBXTargetDependency */,
\t\t\t);
\t\t\tname = TrackRelayPlannerTests;
\t\t\tproductName = TrackRelayPlannerTests;
\t\t\tproductReference = {PRODUCT_TEST} /* TrackRelayPlannerTests.xctest */;
\t\t\tproductType = "com.apple.product-type.bundle.unit-test";
\t\t}};
/* End PBXNativeTarget section */

/* Begin PBXProject section */
\t\t{PROJECT_ID} /* Project object */ = {{
\t\t\tisa = PBXProject;
\t\t\tattributes = {{
\t\t\t\tBuildIndependentTargetsInParallel = 1;
\t\t\t\tLastSwiftUpdateCheck = 1600;
\t\t\t\tLastUpgradeCheck = 1600;
\t\t\t\tTargetAttributes = {{
\t\t\t\t\t{TARGET_APP} = {{
\t\t\t\t\t\tCreatedOnToolsVersion = 16.0;
\t\t\t\t\t}};
\t\t\t\t\t{TARGET_TEST} = {{
\t\t\t\t\t\tCreatedOnToolsVersion = 16.0;
\t\t\t\t\t\tTestTargetID = {TARGET_APP};
\t\t\t\t\t}};
\t\t\t\t}};
\t\t\t}};
\t\t\tbuildConfigurationList = {CONFIG_LIST_PROJECT} /* Build configuration list for PBXProject "TrackRelayPlanner" */;
\t\t\tcompatibilityVersion = "Xcode 14.0";
\t\t\tdevelopmentRegion = en;
\t\t\thasScannedForEncodings = 0;
\t\t\tknownRegions = (
\t\t\t\ten,
\t\t\t\tBase,
\t\t\t);
\t\t\tmainGroup = {MAIN_GROUP};
\t\t\tproductRefGroup = {PRODUCTS_GROUP} /* Products */;
\t\t\tprojectDirPath = "";
\t\t\tprojectRoot = "";
\t\t\ttargets = (
\t\t\t\t{TARGET_APP} /* TrackRelayPlanner */,
\t\t\t\t{TARGET_TEST} /* TrackRelayPlannerTests */,
\t\t\t);
\t\t}};
/* End PBXProject section */

/* Begin PBXResourcesBuildPhase section */
\t\t{RESOURCES_PHASE_APP} /* Resources */ = {{
\t\t\tisa = PBXResourcesBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
\t\t\t\t{ASSETS_BUILD} /* Assets.xcassets in Resources */,
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
/* End PBXResourcesBuildPhase section */

/* Begin PBXSourcesBuildPhase section */
\t\t{SOURCES_PHASE_APP} /* Sources */ = {{
\t\t\tisa = PBXSourcesBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
{chr(10).join(build_entries_app)}
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
\t\t{SOURCES_PHASE_TEST} /* Sources */ = {{
\t\t\tisa = PBXSourcesBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
{chr(10).join(build_entries_test)}
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
/* End PBXSourcesBuildPhase section */

/* Begin PBXTargetDependency section */
\t\t{TARGET_DEPENDENCY} /* PBXTargetDependency */ = {{
\t\t\tisa = PBXTargetDependency;
\t\t\ttarget = {TARGET_APP} /* TrackRelayPlanner */;
\t\t\ttargetProxy = {CONTAINER_PROXY} /* PBXContainerItemProxy */;
\t\t}};
/* End PBXTargetDependency section */

/* Begin PBXContainerItemProxy section */
\t\t{CONTAINER_PROXY} /* PBXContainerItemProxy */ = {{
\t\t\tisa = PBXContainerItemProxy;
\t\t\tcontainerPortal = {PROJECT_ID} /* Project object */;
\t\t\tproxyType = 1;
\t\t\tremoteGlobalIDString = {TARGET_APP};
\t\t\tremoteInfo = TrackRelayPlanner;
\t\t}};
/* End PBXContainerItemProxy section */

/* Begin XCBuildConfiguration section */
\t\t{DEBUG_PROJECT} /* Debug */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
\t\t\t\tALWAYS_SEARCH_USER_PATHS = NO;
\t\t\t\tCLANG_ENABLE_MODULES = YES;
\t\t\t\tCOPY_PHASE_STRIP = NO;
\t\t\t\tDEBUG_INFORMATION_FORMAT = dwarf;
\t\t\t\tENABLE_TESTABILITY = YES;
\t\t\t\tGCC_DYNAMIC_NO_PIC = NO;
\t\t\t\tGCC_OPTIMIZATION_LEVEL = 0;
\t\t\t\tGCC_PREPROCESSOR_DEFINITIONS = (
\t\t\t\t\t"DEBUG=1",
\t\t\t\t\t"$(inherited)",
\t\t\t\t);
\t\t\t\tIPHONEOS_DEPLOYMENT_TARGET = 17.0;
\t\t\t\tMTL_ENABLE_DEBUG_INFO = INCLUDE_SOURCE;
\t\t\t\tONLY_ACTIVE_ARCH = YES;
\t\t\t\tSDKROOT = iphoneos;
\t\t\t\tSWIFT_ACTIVE_COMPILATION_CONDITIONS = DEBUG;
\t\t\t\tSWIFT_OPTIMIZATION_LEVEL = "-Onone";
\t\t\t}};
\t\t\tname = Debug;
\t\t}};
\t\t{RELEASE_PROJECT} /* Release */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
\t\t\t\tALWAYS_SEARCH_USER_PATHS = NO;
\t\t\t\tCLANG_ENABLE_MODULES = YES;
\t\t\t\tCOPY_PHASE_STRIP = NO;
\t\t\t\tDEBUG_INFORMATION_FORMAT = "dwarf-with-dsym";
\t\t\t\tIPHONEOS_DEPLOYMENT_TARGET = 17.0;
\t\t\t\tSDKROOT = iphoneos;
\t\t\t\tSWIFT_COMPILATION_MODE = wholemodule;
\t\t\t\tVALIDATE_PRODUCT = YES;
\t\t\t}};
\t\t\tname = Release;
\t\t}};
\t\t{DEBUG_APP} /* Debug */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
\t\t\t\tASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;
\t\t\t\tCODE_SIGN_STYLE = Automatic;
\t\t\t\tCURRENT_PROJECT_VERSION = 1;
\t\t\t\tDEVELOPMENT_TEAM = "{DEVELOPMENT_TEAM}";
\t\t\t\tGENERATE_INFOPLIST_FILE = YES;
\t\t\t\t"INFOPLIST_KEY_UIApplicationSceneManifest_Generation[sdk=iphoneos*]" = YES;
\t\t\t\t"INFOPLIST_KEY_UIApplicationSceneManifest_Generation[sdk=iphonesimulator*]" = YES;
\t\t\t\t"INFOPLIST_KEY_UILaunchScreen_Generation[sdk=iphoneos*]" = YES;
\t\t\t\t"INFOPLIST_KEY_UILaunchScreen_Generation[sdk=iphonesimulator*]" = YES;
\t\t\t\t"INFOPLIST_KEY_UISupportedInterfaceOrientations[sdk=iphoneos*]" = UIInterfaceOrientationPortrait;
\t\t\t\t"INFOPLIST_KEY_UISupportedInterfaceOrientations[sdk=iphonesimulator*]" = UIInterfaceOrientationPortrait;
\t\t\t\t"INFOPLIST_KEY_UISupportedInterfaceOrientations~ipad[sdk=iphoneos*]" = "UIInterfaceOrientationPortrait UIInterfaceOrientationPortraitUpsideDown UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight";
\t\t\t\t"INFOPLIST_KEY_UISupportedInterfaceOrientations~ipad[sdk=iphonesimulator*]" = "UIInterfaceOrientationPortrait UIInterfaceOrientationPortraitUpsideDown UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight";
\t\t\t\t"INFOPLIST_KEY_LSApplicationCategoryType[sdk=macosx*]" = "public.app-category.sports";
\t\t\t\tLD_RUNPATH_SEARCH_PATHS = (
\t\t\t\t\t"$(inherited)",
\t\t\t\t\t"@executable_path/Frameworks",
\t\t\t\t);
\t\t\t\tMACOSX_DEPLOYMENT_TARGET = 14.0;
\t\t\t\tMARKETING_VERSION = 1.0;
\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = com.trackrelay.planner;
\t\t\t\tPRODUCT_NAME = "$(TARGET_NAME)";
\t\t\t\tSDKROOT = auto;
\t\t\t\tSUPPORTED_PLATFORMS = "iphoneos iphonesimulator macosx";
\t\t\t\tSWIFT_EMIT_LOC_STRINGS = YES;
\t\t\t\tSWIFT_VERSION = 5.0;
\t\t\t\t"TARGETED_DEVICE_FAMILY[sdk=iphoneos*]" = "1,2";
\t\t\t\t"TARGETED_DEVICE_FAMILY[sdk=iphonesimulator*]" = "1,2";
\t\t\t}};
\t\t\tname = Debug;
\t\t}};
\t\t{RELEASE_APP} /* Release */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
\t\t\t\tASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;
\t\t\t\tCODE_SIGN_STYLE = Automatic;
\t\t\t\tCURRENT_PROJECT_VERSION = 1;
\t\t\t\tDEVELOPMENT_TEAM = "{DEVELOPMENT_TEAM}";
\t\t\t\tGENERATE_INFOPLIST_FILE = YES;
\t\t\t\t"INFOPLIST_KEY_UIApplicationSceneManifest_Generation[sdk=iphoneos*]" = YES;
\t\t\t\t"INFOPLIST_KEY_UIApplicationSceneManifest_Generation[sdk=iphonesimulator*]" = YES;
\t\t\t\t"INFOPLIST_KEY_UILaunchScreen_Generation[sdk=iphoneos*]" = YES;
\t\t\t\t"INFOPLIST_KEY_UILaunchScreen_Generation[sdk=iphonesimulator*]" = YES;
\t\t\t\t"INFOPLIST_KEY_UISupportedInterfaceOrientations[sdk=iphoneos*]" = UIInterfaceOrientationPortrait;
\t\t\t\t"INFOPLIST_KEY_UISupportedInterfaceOrientations[sdk=iphonesimulator*]" = UIInterfaceOrientationPortrait;
\t\t\t\t"INFOPLIST_KEY_UISupportedInterfaceOrientations~ipad[sdk=iphoneos*]" = "UIInterfaceOrientationPortrait UIInterfaceOrientationPortraitUpsideDown UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight";
\t\t\t\t"INFOPLIST_KEY_UISupportedInterfaceOrientations~ipad[sdk=iphonesimulator*]" = "UIInterfaceOrientationPortrait UIInterfaceOrientationPortraitUpsideDown UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight";
\t\t\t\t"INFOPLIST_KEY_LSApplicationCategoryType[sdk=macosx*]" = "public.app-category.sports";
\t\t\t\tLD_RUNPATH_SEARCH_PATHS = (
\t\t\t\t\t"$(inherited)",
\t\t\t\t\t"@executable_path/Frameworks",
\t\t\t\t);
\t\t\t\tMACOSX_DEPLOYMENT_TARGET = 14.0;
\t\t\t\tMARKETING_VERSION = 1.0;
\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = com.trackrelay.planner;
\t\t\t\tPRODUCT_NAME = "$(TARGET_NAME)";
\t\t\t\tSDKROOT = auto;
\t\t\t\tSUPPORTED_PLATFORMS = "iphoneos iphonesimulator macosx";
\t\t\t\tSWIFT_EMIT_LOC_STRINGS = YES;
\t\t\t\tSWIFT_VERSION = 5.0;
\t\t\t\t"TARGETED_DEVICE_FAMILY[sdk=iphoneos*]" = "1,2";
\t\t\t\t"TARGETED_DEVICE_FAMILY[sdk=iphonesimulator*]" = "1,2";
\t\t\t}};
\t\t\tname = Release;
\t\t}};
\t\t{DEBUG_TEST} /* Debug */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
\t\t\t\tBUNDLE_LOADER = "$(TEST_HOST)";
\t\t\t\tCODE_SIGN_STYLE = Automatic;
\t\t\t\tCURRENT_PROJECT_VERSION = 1;
\t\t\t\tGENERATE_INFOPLIST_FILE = YES;
\t\t\t\tIPHONEOS_DEPLOYMENT_TARGET = 17.0;
\t\t\t\tMARKETING_VERSION = 1.0;
\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = com.trackrelay.plannerTests;
\t\t\t\tPRODUCT_NAME = "$(TARGET_NAME)";
\t\t\t\tSWIFT_VERSION = 5.0;
\t\t\t\tTARGETED_DEVICE_FAMILY = "1,2";
\t\t\t\tTEST_HOST = "$(BUILT_PRODUCTS_DIR)/TrackRelayPlanner.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/TrackRelayPlanner";
\t\t\t}};
\t\t\tname = Debug;
\t\t}};
\t\t{RELEASE_TEST} /* Release */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
\t\t\t\tBUNDLE_LOADER = "$(TEST_HOST)";
\t\t\t\tCODE_SIGN_STYLE = Automatic;
\t\t\t\tCURRENT_PROJECT_VERSION = 1;
\t\t\t\tGENERATE_INFOPLIST_FILE = YES;
\t\t\t\tIPHONEOS_DEPLOYMENT_TARGET = 17.0;
\t\t\t\tMARKETING_VERSION = 1.0;
\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = com.trackrelay.plannerTests;
\t\t\t\tPRODUCT_NAME = "$(TARGET_NAME)";
\t\t\t\tSWIFT_VERSION = 5.0;
\t\t\t\tTARGETED_DEVICE_FAMILY = "1,2";
\t\t\t\tTEST_HOST = "$(BUILT_PRODUCTS_DIR)/TrackRelayPlanner.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/TrackRelayPlanner";
\t\t\t}};
\t\t\tname = Release;
\t\t}};
/* End XCBuildConfiguration section */

/* Begin XCConfigurationList section */
\t\t{CONFIG_LIST_PROJECT} /* Build configuration list for PBXProject "TrackRelayPlanner" */ = {{
\t\t\tisa = XCConfigurationList;
\t\t\tbuildConfigurations = (
\t\t\t\t{DEBUG_PROJECT} /* Debug */,
\t\t\t\t{RELEASE_PROJECT} /* Release */,
\t\t\t);
\t\t\tdefaultConfigurationIsVisible = 0;
\t\t\tdefaultConfigurationName = Release;
\t\t}};
\t\t{CONFIG_LIST_APP} /* Build configuration list for PBXNativeTarget "TrackRelayPlanner" */ = {{
\t\t\tisa = XCConfigurationList;
\t\t\tbuildConfigurations = (
\t\t\t\t{DEBUG_APP} /* Debug */,
\t\t\t\t{RELEASE_APP} /* Release */,
\t\t\t);
\t\t\tdefaultConfigurationIsVisible = 0;
\t\t\tdefaultConfigurationName = Release;
\t\t}};
\t\t{CONFIG_LIST_TEST} /* Build configuration list for PBXNativeTarget "TrackRelayPlannerTests" */ = {{
\t\t\tisa = XCConfigurationList;
\t\t\tbuildConfigurations = (
\t\t\t\t{DEBUG_TEST} /* Debug */,
\t\t\t\t{RELEASE_TEST} /* Release */,
\t\t\t);
\t\t\tdefaultConfigurationIsVisible = 0;
\t\t\tdefaultConfigurationName = Release;
\t\t}};
/* End XCConfigurationList section */
\t}};
\trootObject = {PROJECT_ID} /* Project object */;
}}
"""

PROJECT_DIR.mkdir(parents=True, exist_ok=True)
(PROJECT_DIR / "project.pbxproj").write_text(pbxproj, encoding="utf-8")
print(f"Wrote {PROJECT_DIR / 'project.pbxproj'}")

#!/usr/bin/env python3
"""Writes CardScanner.xcodeproj. The App and Tests folders are linked as folders, so new files are picked up without running this again (needs Xcode 16 or later)."""
import hashlib, os
root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
def i(name): return hashlib.md5(name.encode()).hexdigest()[:24].upper()
def q(v): return v if v and all(c.isalnum() or c in '._/' for c in v) else '"' + v.replace('\\', '\\\\').replace('"', '\\"') + '"'
def obj(key, note, fields):
    def val(v, d):
        t = '\t' * d
        if isinstance(v, dict): return '{\n' + ''.join(f'{t}\t{q(k)} = {val(x, d + 1)};\n' for k, x in v.items()) + t + '}'
        if isinstance(v, list): return '(\n' + ''.join(f'{t}\t{val(x, d + 1)},\n' for x in v) + t + ')'
        return q(str(v))
    return f'\t\t{i(key)} /* {note} */ = {val(fields, 2)};\n'

base = {'ALWAYS_SEARCH_USER_PATHS': 'NO', 'CLANG_ENABLE_MODULES': 'YES', 'CLANG_ENABLE_OBJC_ARC': 'YES', 'COPY_PHASE_STRIP': 'NO', 'CURRENT_PROJECT_VERSION': '1', 'ENABLE_STRICT_OBJC_MSGSEND': 'YES',
        'ENABLE_USER_SCRIPT_SANDBOXING': 'YES', 'GCC_NO_COMMON_BLOCKS': 'YES', 'IPHONEOS_DEPLOYMENT_TARGET': '17.0', 'MARKETING_VERSION': '1.0', 'SDKROOT': 'iphoneos',
        'SWIFT_ENABLE_BARE_SLASH_REGEX': 'YES', 'SWIFT_VERSION': '5.0'}
debug = {**base, 'DEBUG_INFORMATION_FORMAT': 'dwarf', 'ENABLE_TESTABILITY': 'YES', 'GCC_OPTIMIZATION_LEVEL': '0', 'ONLY_ACTIVE_ARCH': 'YES', 'SWIFT_ACTIVE_COMPILATION_CONDITIONS': 'DEBUG $(inherited)', 'SWIFT_OPTIMIZATION_LEVEL': '-Onone'}
release = {**base, 'DEBUG_INFORMATION_FORMAT': 'dwarf-with-dsym', 'ENABLE_NS_ASSERTIONS': 'NO', 'SWIFT_COMPILATION_MODE': 'wholemodule', 'VALIDATE_PRODUCT': 'YES'}
app = {'ASSETCATALOG_COMPILER_APPICON_NAME': 'AppIcon', 'ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME': 'AccentColor', 'CODE_SIGN_STYLE': 'Automatic', 'GENERATE_INFOPLIST_FILE': 'NO', 'INFOPLIST_FILE': 'Info.plist',
       'LD_RUNPATH_SEARCH_PATHS': ['$(inherited)', '@executable_path/Frameworks'], 'PRODUCT_BUNDLE_IDENTIFIER': 'com.jacjoseph.cardscanner', 'PRODUCT_NAME': '$(TARGET_NAME)',
       'SUPPORTED_PLATFORMS': 'iphoneos iphonesimulator', 'SUPPORTS_MACCATALYST': 'NO', 'TARGETED_DEVICE_FAMILY': '1'}
test = {'BUNDLE_LOADER': '$(TEST_HOST)', 'CODE_SIGN_STYLE': 'Automatic', 'GENERATE_INFOPLIST_FILE': 'YES', 'PRODUCT_BUNDLE_IDENTIFIER': 'com.jacjoseph.cardscanner.tests', 'PRODUCT_NAME': '$(TARGET_NAME)',
        'SUPPORTED_PLATFORMS': 'iphoneos iphonesimulator', 'TARGETED_DEVICE_FAMILY': '1', 'TEST_HOST': '$(BUILT_PRODUCTS_DIR)/CardScanner.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/CardScanner'}

out = ''
out += obj('proxy', 'PBXContainerItemProxy', {'isa': 'PBXContainerItemProxy', 'containerPortal': i('project'), 'proxyType': '1', 'remoteGlobalIDString': i('app'), 'remoteInfo': 'CardScanner'})
out += obj('app.product', 'CardScanner.app', {'isa': 'PBXFileReference', 'explicitFileType': 'wrapper.application', 'includeInIndex': '0', 'path': 'CardScanner.app', 'sourceTree': 'BUILT_PRODUCTS_DIR'})
out += obj('tests.product', 'CardScannerTests.xctest', {'isa': 'PBXFileReference', 'explicitFileType': 'wrapper.cfbundle', 'includeInIndex': '0', 'path': 'CardScannerTests.xctest', 'sourceTree': 'BUILT_PRODUCTS_DIR'})
out += obj('info', 'Info.plist', {'isa': 'PBXFileReference', 'lastKnownFileType': 'text.plist.xml', 'path': 'Info.plist', 'sourceTree': '<group>'})
for key, path in (('app', 'App'), ('tests', 'Tests')):
    out += obj(key + '.folder', path, {'isa': 'PBXFileSystemSynchronizedRootGroup', 'path': path, 'sourceTree': '<group>'})
out += obj('main', 'Main', {'isa': 'PBXGroup', 'children': [i('app.folder'), i('tests.folder'), i('info'), i('products')], 'sourceTree': '<group>'})
out += obj('products', 'Products', {'isa': 'PBXGroup', 'children': [i('app.product'), i('tests.product')], 'name': 'Products', 'sourceTree': '<group>'})
for key, name, kind in (('app', 'CardScanner', 'com.apple.product-type.application'), ('tests', 'CardScannerTests', 'com.apple.product-type.bundle.unit-test')):
    for phase in ('Sources', 'Frameworks', 'Resources'):
        out += obj(key + phase, phase, {'isa': f'PBX{phase}BuildPhase', 'buildActionMask': '2147483647', 'files': [], 'runOnlyForDeploymentPostprocessing': '0'})
    out += obj(key, name, {'isa': 'PBXNativeTarget', 'buildConfigurationList': i(key + '.configs'), 'buildPhases': [i(key + p) for p in ('Sources', 'Frameworks', 'Resources')], 'buildRules': [],
        'dependencies': [i('dependency')] if key == 'tests' else [], 'fileSystemSynchronizedGroups': [i(key + '.folder')], 'name': name, 'packageProductDependencies': [], 'productName': name, 'productReference': i(key + '.product'), 'productType': kind})
out += obj('dependency', 'PBXTargetDependency', {'isa': 'PBXTargetDependency', 'target': i('app'), 'targetProxy': i('proxy')})
out += obj('project', 'Project object', {'isa': 'PBXProject', 'attributes': {'BuildIndependentTargetsInParallel': '1', 'LastSwiftUpdateCheck': '2600', 'LastUpgradeCheck': '2600', 'TargetAttributes': {i('app'): {'CreatedOnToolsVersion': '26.0'}, i('tests'): {'CreatedOnToolsVersion': '26.0', 'TestTargetID': i('app')}}},
    'buildConfigurationList': i('project.configs'), 'developmentRegion': 'en', 'hasScannedForEncodings': '0', 'knownRegions': ['en', 'Base'], 'mainGroup': i('main'), 'minimizedProjectReferenceProxies': '1', 'preferredProjectObjectVersion': '77',
    'productRefGroup': i('products'), 'projectDirPath': '', 'projectRoot': '', 'targets': [i('app'), i('tests')]})
for key, d, r in (('project', debug, release), ('app', app, app), ('tests', test, test)):
    for name, settings in (('Debug', d), ('Release', r)):
        out += obj(f'{key}.{name}', name, {'isa': 'XCBuildConfiguration', 'buildSettings': dict(sorted(settings.items())), 'name': name})
    out += obj(key + '.configs', 'Configurations', {'isa': 'XCConfigurationList', 'buildConfigurations': [i(key + '.Debug'), i(key + '.Release')], 'defaultConfigurationIsVisible': '0', 'defaultConfigurationName': 'Release'})

folder = os.path.join(root, 'CardScanner.xcodeproj'); os.makedirs(os.path.join(folder, 'xcshareddata/xcschemes'), exist_ok=True)
open(os.path.join(folder, 'project.pbxproj'), 'w').write('// !$*UTF8*$!\n{\n\tarchiveVersion = 1;\n\tclasses = {\n\t};\n\tobjectVersion = 77;\n\tobjects = {\n' + out + f'\t}};\n\trootObject = {i("project")} /* Project object */;\n}}\n')
def ref(key, product, name): return f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{i(key)}" BuildableName="{product}" BlueprintName="{name}" ReferencedContainer="container:CardScanner.xcodeproj"/>'
a, t = ref('app', 'CardScanner.app', 'CardScanner'), ref('tests', 'CardScannerTests.xctest', 'CardScannerTests')
run = f'<BuildableProductRunnable runnableDebuggingMode="0">{a}</BuildableProductRunnable>'
open(os.path.join(folder, 'xcshareddata/xcschemes/CardScanner.xcscheme'), 'w').write(f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="2600" version="1.7">
<BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES"><BuildActionEntries><BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">{a}</BuildActionEntry></BuildActionEntries></BuildAction>
<TestAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.DebuggerFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv="YES"><Testables><TestableReference skipped="NO">{t}</TestableReference></Testables></TestAction>
<LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.DebuggerFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" debugServiceExtension="internal" allowLocationSimulation="YES">{run}</LaunchAction>
<ProfileAction buildConfiguration="Release" shouldUseLaunchSchemeArgsEnv="YES" savedToolIdentifier="" useCustomWorkingDirectory="NO" debugDocumentVersioning="YES">{run}</ProfileAction>
<AnalyzeAction buildConfiguration="Debug"/>
<ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/>
</Scheme>
''')

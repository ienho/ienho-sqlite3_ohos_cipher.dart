@TestOn('vm')
library;

import 'dart:io';

import 'package:code_assets/code_assets.dart';
import 'package:hooks/hooks.dart';
import 'package:sqlite3/src/hook/asset_hashes.dart';
import 'package:sqlite3/src/hook/compile/description.dart';
import 'package:test/test.dart';
import 'package:test_descriptor/test_descriptor.dart' as d;

import '../../hook/build.dart' as hook;

void main() {
  test('selects bundled SQLCipher for HarmonyOS compatibility input', () async {
    await testBuildHook(
      userDefines: PackageUserDefines(
        workspacePubspec: PackageUserDefinesSource(
          defines: {'source': 'sqlcipher'},
          basePath: Uri.file(d.sandbox),
        ),
      ),
      mainMethod: (args) {
        return build(args, (input, outputs) async {
          expect(SqliteBinary.forBuild(input), isA<OhosSqlcipher>());
        });
      },
      check: (_, _) {},
      extensions: [
        CodeAssetExtension(
          targetArchitecture: Architecture.arm64,
          targetOS: OS.linux,
          linkModePreference: LinkModePreference.dynamic,
        ),
      ],
    );
  });

  test('copies the matching bundled HarmonyOS SQLCipher library', () async {
    await testBuildHook(
      userDefines: PackageUserDefines(
        workspacePubspec: PackageUserDefinesSource(
          defines: {'source': 'sqlcipher'},
          basePath: Uri.file(d.sandbox),
        ),
      ),
      mainMethod: hook.main,
      check: (input, output) {
        final [asset] = output.assets.code;
        final file = File.fromUri(asset.file!);
        expect(file.path, endsWith('libsqlcipher.so'));
        expect(file.lengthSync(), greaterThan(0));
        expect(
          output.dependencies,
          contains(
            input.packageRoot.resolve(
              '../.cipher_builds/libsqlcipher.arm64-v8a.so',
            ),
          ),
        );
      },
      extensions: [
        CodeAssetExtension(
          targetArchitecture: Architecture.arm64,
          targetOS: OS.linux,
          linkModePreference: LinkModePreference.dynamic,
        ),
      ],
    );
  });

  test('keeps using release assets for real Linux builds', () async {
    await testBuildHook(
      userDefines: PackageUserDefines(
        workspacePubspec: PackageUserDefinesSource(
          defines: {'source': 'sqlcipher'},
          basePath: Uri.file(d.sandbox),
        ),
      ),
      mainMethod: (args) {
        return build(args, (input, outputs) async {
          expect(
            SqliteBinary.forBuild(input),
            isA<PrecompiledFromGithubAssets>(),
          );
        });
      },
      check: (_, _) {},
      extensions: [
        CodeAssetExtension(
          targetArchitecture: Architecture.arm64,
          targetOS: OS.linux,
          linkModePreference: LinkModePreference.dynamic,
          cCompiler: CCompilerConfig(
            archiver: Uri.file(Platform.resolvedExecutable),
            compiler: Uri.file(Platform.resolvedExecutable),
            linker: Uri.file(Platform.resolvedExecutable),
          ),
        ),
      ],
    );
  });

  test('maps HarmonyOS architectures to bundled filenames', () {
    const binary = OhosSqlcipher();
    expect(
      binary.sourceFilename(Architecture.arm),
      'libsqlcipher.armeabi-v7a.so',
    );
    expect(
      binary.sourceFilename(Architecture.arm64),
      'libsqlcipher.arm64-v8a.so',
    );
    expect(binary.sourceFilename(Architecture.x64), 'libsqlcipher.x86_64.so');
    expect(
      () => binary.sourceFilename(Architecture.ia32),
      throwsUnsupportedError,
    );
  });

  test('system with custom name', () async {
    await testBuildHook(
      userDefines: PackageUserDefines(
        workspacePubspec: PackageUserDefinesSource(
          defines: {'source': 'system', 'name': 'sqlcipher'},
          basePath: Uri.file(d.sandbox),
        ),
      ),
      mainMethod: hook.main,
      check: (input, output) {
        expect(output.assets.code, [
          isA<CodeAsset>().having(
            (e) => e.linkMode,
            'linkMode',
            DynamicLoadingSystem(Uri.parse('sqlcipher.dll')),
          ),
        ]);
      },
      extensions: [
        CodeAssetExtension(
          targetArchitecture: Architecture.arm64,
          targetOS: OS.windows,
          linkModePreference: LinkModePreference.dynamic,
        ),
      ],
    );
  });

  test('can use custom download url', () async {
    await testBuildHook(
      mainMethod: (args) {
        return build(args, (input, outputs) async {
          final config =
              SqliteBinary.forBuild(input) as PrecompiledFromGithubAssets;

          expect(
            config.downloadUri('test.so').toString(),
            'https://github.com/simolus3/sqlite3.dart/releases/download/$releaseTag/test.so',
          );
        });
      },
      check: (_, _) {},
      extensions: [],
    );

    await testBuildHook(
      userDefines: PackageUserDefines(
        workspacePubspec: PackageUserDefinesSource(
          defines: {
            'source': 'sqlcipher',
            'url_pattern':
                r'https://artifacts.example.org/$RELEASE_TAG/$FILENAME',
          },
          basePath: Uri.file(d.sandbox),
        ),
      ),
      mainMethod: (args) {
        return build(args, (input, outputs) async {
          final config =
              SqliteBinary.forBuild(input) as PrecompiledFromGithubAssets;

          expect(
            config.downloadUri('test.so').toString(),
            'https://artifacts.example.org/$releaseTag/test.so',
          );
        });
      },
      check: (_, _) {},
      extensions: [],
    );
  });
}

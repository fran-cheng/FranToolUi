import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as path;
import 'package:yaml/yaml.dart';
import 'package:xml/xml.dart';

class ApkParser {
  String mApkDecodePath = "";
  String mApkPath = "";

  // 判断当前是否是Debug模式（Flutter内置常量）
  bool get isDebugMode {
    bool inDebug = false;
    assert(inDebug = true); // assert仅在Debug模式生效
    return inDebug;
  }

  Future<String> apktoolDecode(
    BuildContext context,
    String apkPath, {
    bool force = false,
  }) async {
    mApkPath = apkPath;
    String outputPath = "";
    try {
      String jarPath = getApktoolInJarPath();
      String javaPath = getJavaPath();
      if (!await File(jarPath).exists()) {
        throw Exception("内置JAR文件不存在：$jarPath");
      }
      if (!await File(javaPath).exists()) {
        throw Exception("内置JRE的java.exe不存在：$javaPath");
      }
      outputPath = path.join(
        path.dirname(jarPath),
        path.basenameWithoutExtension(apkPath),
      );
      if (!await Directory(outputPath).exists() || force) {
        List<String> cmd = [
          javaPath,
          "-jar",
          jarPath,
          "d",
          "--only-main-classes",
          "-f",
          "--only-main-classes",
          apkPath,
          '-out',
          outputPath,
        ];
        // if (true) {
        //   print(cmd.join(" "));
        //   return "";
        // }

        // 1. 创建 SnackBar（底部显示，带进度条）
        final snackBar = SnackBar(
          backgroundColor: Colors.grey[800],
          content: Column(
            mainAxisSize: MainAxisSize.min, // 自适应高度
            children: [
              const Text(
                "正在解析APK，请稍候...",
                style: TextStyle(color: Colors.white),
              ),
              const SizedBox(height: 8),
              LinearProgressIndicator(
                // 底部线性进度条
                backgroundColor: Colors.grey[600],
                valueColor: const AlwaysStoppedAnimation<Color>(Colors.blue),
              ),
            ],
          ),
          duration: const Duration(days: 1), // 手动控制关闭，避免自动消失
          behavior: SnackBarBehavior.fixed, // 固定在底部（Windows/桌面端必加）
        );
        ScaffoldMessenger.of(context).showSnackBar(snackBar);

        Process process = await Process.start(
          cmd.join(" "),
          [],
          runInShell: true,
          workingDirectory: path.dirname(jarPath), // JRE所在目录
        );

        process.stdout
            .transform(SystemEncoding().decoder)
            .listen(
              (String chunk) {
                if (chunk.trim().isNotEmpty) {
                  print(chunk);
                }
              },
              onDone: () => print("onDone"), // 流结束时触发
              onError: (e) => print("onError： $e"),
            );

        // 3. 实时监听stderr（标准错误输出）
        process.stderr.transform(SystemEncoding().decoder).listen((
          String chunk,
        ) {
          // 实时处理每一块错误输出（过滤_JAVA_OPTIONS提示）
          if (chunk.trim().isNotEmpty) {
            print(chunk);
          }
        }, onError: (e) => print("onError： $e"));

        // 4. 等待进程退出，获取退出码
        int exitCode = await process.exitCode;
        if (exitCode != 0) {
          throw Exception("JAR执行错误：未知错误");
        }
        ScaffoldMessenger.of(context).hideCurrentSnackBar(); // 关闭进度条
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("APK 解析成功！"),
            backgroundColor: Colors.green,
            duration: Duration(seconds: 2),
          ),
        );
      }
      mApkDecodePath = outputPath;
      return outputPath;
    } catch (e) {
      print("调用内置JAR失败：$e");
      ScaffoldMessenger.of(context).hideCurrentSnackBar(); // 关闭进度条
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("解析失败：$e"),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 3),
        ),
      );
      return outputPath;
    }
  }

  Future<void> apktoolBuild(
    BuildContext context,
    String decodePath,
    String outApkPath,
    String keyStore,
    String keyPassword,
  ) async {
    try {
      final snackBar = SnackBar(
        backgroundColor: Colors.grey[800],
        content: Column(
          mainAxisSize: MainAxisSize.min, // 自适应高度
          children: [
            const Text("正在回编APK，请稍候...", style: TextStyle(color: Colors.white)),
            const SizedBox(height: 8),
            LinearProgressIndicator(
              // 底部线性进度条
              backgroundColor: Colors.grey[600],
              valueColor: const AlwaysStoppedAnimation<Color>(Colors.blue),
            ),
          ],
        ),
        duration: const Duration(days: 1), // 手动控制关闭，避免自动消失
        behavior: SnackBarBehavior.fixed, // 固定在底部（Windows/桌面端必加）
      );
      ScaffoldMessenger.of(context).showSnackBar(snackBar);
      String apktoolJar = getApktoolInJarPath();
      String javaPath = getJavaPath();
      Process processBuild = await Process.start(
        javaPath,
        ['-jar', apktoolJar, 'b', decodePath],
        runInShell: true,
        // workingDirectory: path.dirname(jarPath), // JRE所在目录
      );
      processBuild.stdout
          .transform(SystemEncoding().decoder)
          .listen(
            (String chunk) {
              if (chunk.trim().isNotEmpty) {
                print(chunk);
              }
            },
            onDone: () => print("onDone"), // 流结束时触发
            onError: (e) => print("onError： $e"),
          );

      // 3. 实时监听stderr（标准错误输出）
      processBuild.stderr.transform(SystemEncoding().decoder).listen((
        String chunk,
      ) {
        // 实时处理每一块错误输出（过滤_JAVA_OPTIONS提示）
        if (chunk.trim().isNotEmpty) {
          print(chunk);
        }
      }, onError: (e) => print("onError： $e"));

      // 4. 等待进程退出，获取退出码
      int exitCode = await processBuild.exitCode;
      if (exitCode != 0) {
        throw Exception("回编失败");
      }

      Directory distDir = Directory(path.join(decodePath, "dist"));
      String zipTempFile = path.join(decodePath, "zipTemp.apk");
      await for (FileSystemEntity entity in distDir.list()) {
        if (entity is File) {
          final String dirName = path.extension(entity.path);
          if (dirName == ".apk") {
            //   对齐
            Process processZip = await Process.start(getZipAlignPath(), [
              '-f',
              '4',
              entity.path,
              zipTempFile,
            ], runInShell: true);

            int exitCode = await processZip.exitCode;
            if (exitCode != 0) {
              throw Exception("对齐失败");
            }
          }
        }
      }

      // 签名
      Process processSign = await Process.start(javaPath, [
        '-jar',
        getSignJarPath(),
        'sign',
        '--ks',
        keyStore,
        '--ks-pass',
        'pass:$keyPassword',
        '--in',
        zipTempFile,
        '--out',
        outApkPath,
      ], runInShell: true);
      if (await processSign.exitCode != 0) {
        throw Exception("签名失败:");
      }
      File(zipTempFile).delete();
      ScaffoldMessenger.of(context).hideCurrentSnackBar(); // 关闭进度条
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("APK 构建成功！"),
          backgroundColor: Colors.green,
          duration: Duration(seconds: 2),
        ),
      );
    } catch (e) {
      print("回编失败：$e");
      ScaffoldMessenger.of(context).hideCurrentSnackBar(); // 关闭进度条
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("回编失败：$e"),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 3),
        ),
      );
    }
  }

  // 解析Assets中的yml文件
  Future<Map<String, dynamic>> parseApktoolYml({String? apktoolYmlPath}) async {
    apktoolYmlPath ??= path.join(mApkDecodePath, "apktool.yml");
    // print("fran : $apktoolYmlPath");
    String ymlContent = File(apktoolYmlPath).readAsStringSync().trim();
    try {
      dynamic yamlResult = loadYaml(ymlContent);
      Map<String, dynamic> result = Map<String, dynamic>.from(yamlResult);
      // if (true) {
      //   print("ymlContent : " + ymlContent);
      //   print( result["versionInfo"]["versionName"]);
      //   return {};
      // }
      // // 3. 转换为普通Map（方便后续操作，YamlMap和普通Map用法一致，但可转换）
      // Map<String, dynamic> config = Map<String, dynamic>.from(yamlMap);
      //
      // // 示例：读取配置值
      // String minSdkVersion = config['sdkInfo']['minSdkVersion'];
      // String targetSdkVersion = config['sdkInfo']['targetSdkVersion'];
      // // String versionCode = config['versionInfo']['versionCode'];
      // // String versionName = config['versionInfo']['versionName'];
      // print("minSdkVersion：$minSdkVersion，targetSdkVersion：$targetSdkVersion ");

      return result;
    } catch (e) {
      print("解析Assets YML失败：$e");
      return {};
    }
  }

  Future<Map<String, dynamic>> getManifestInfo({String? mainFestPath}) async {
    final Map<String, dynamic> result = {};
    mainFestPath ??= path.join(mApkDecodePath, "AndroidManifest.xml");
    String xmlContent = File(mainFestPath).readAsStringSync().trim();
    final document = XmlDocument.parse(xmlContent);
    // Android 核心命名空间（必须，否则解析不到 android:xxx 属性）
    const String androidNs = 'http://schemas.android.com/apk/res/android';
    final XmlElement manifestNode = document.findElements('manifest').first;
    result['packageName'] = manifestNode.getAttribute('package'); // 包名
    result['versionCode'] = manifestNode.getAttribute(
      'platformBuildVersionCode',
    ); // 版本号（可选）
    result['versionName'] = manifestNode.getAttribute(
      'platformBuildVersionName',
    ); // 版本名称（可选）

    // 3.2 权限列表（uses-permission 节点）
    final List<XmlElement> permissionNodes = manifestNode
        .findElements('uses-permission')
        .toList();
    final List<String> permissions = [];
    for (final permNode in permissionNodes) {
      final String? permName = permNode.getAttribute(
        'name',
        namespace: androidNs,
      );
      if (permName != null && permName.isNotEmpty) {
        permissions.add(permName);
      }
    }
    result['permissions'] = permissions;

    // 3.3 Application 配置
    final XmlElement applicationNode = manifestNode
        .findElements('application')
        .first;
    final Map<String, dynamic> application = {
      'label': applicationNode.getAttribute('label', namespace: androidNs),
      'icon': applicationNode.getAttribute('icon', namespace: androidNs),
      'theme': applicationNode.getAttribute('theme', namespace: androidNs),
      'debuggable':
          applicationNode.getAttribute('debuggable', namespace: androidNs) ==
          'true',
    };
    result['application'] = application;

    // 3.4 Activity 列表（含主 Activity 标记）
    final List<XmlElement> activityNodes = document
        .findAllElements('activity')
        .toList();
    final List<Map<String, dynamic>> activities = [];
    for (final activityNode in activityNodes) {
      final String activityName = activityNode
          .getAttribute('name', namespace: androidNs)
          .toString();
      // 判断是否为主 Activity（MAIN + LAUNCHER）
      final bool isMain = activityNode.findElements('intent-filter').any((
        filter,
      ) {
        final bool hasMainAction = filter
            .findElements('action')
            .any(
              (a) =>
                  a.getAttribute('name', namespace: androidNs) ==
                  'android.intent.action.MAIN',
            );
        final bool hasLauncherCategory = filter
            .findElements('category')
            .any(
              (c) =>
                  c.getAttribute('name', namespace: androidNs) ==
                  'android.intent.category.LAUNCHER',
            );
        return hasMainAction && hasLauncherCategory;
      });
      // 收集 Activity 配置
      activities.add({
        'name': activityName,
        'isMain': isMain,
        'label': activityNode.getAttribute('label', namespace: androidNs),
      });
    }
    result['activities'] = activities;

    return result;
  }

  Future<String> getAppName({String? stringsPath, required String name}) async {
    stringsPath ??= path.join(mApkDecodePath, "res", "values", "strings.xml");
    String xmlContent = File(stringsPath).readAsStringSync().trim();
    final document = XmlDocument.parse(xmlContent);
    // Android 命名空间（必须，否则解析不到 android:xxx 属性）
    // const androidNs = 'http://schemas.android.com/apk/res/android';
    final appNameNode = document
        .findAllElements('string')
        .firstWhere(
          (node) => node.getAttribute('name') == name,
          orElse: () => throw Exception('未找到 $name 节点'),
        );

    // 4. 获取节点文本（应用名）
    final appName = appNameNode.text.trim();
    return appName;
  }

  Future<String> getIconPath(String prefixDir, String iconName) async {
    Directory resDir = Directory(path.join(mApkDecodePath, "res"));
    final List<Directory> mipmapDirs = [];
    await for (final FileSystemEntity entity in resDir.list()) {
      // 3. 筛选：是目录 + 名称以 mipmap 开头
      if (entity is Directory) {
        // 获取文件夹名称（如 "mipmap-hdpi" → 提取最后一段路径）
        final String dirName = path.basename(entity.path);
        // 匹配前缀：mipmap
        if (dirName.startsWith(prefixDir)) {
          mipmapDirs.add(entity);
        }
      }
    }

    await for (final FileSystemEntity entity
        in mipmapDirs[mipmapDirs.length - 1].list()) {
      // 3. 筛选：是目录 + 名称以 mipmap 开头
      if (entity is File) {
        // 获取文件夹名称（如 "mipmap-hdpi" → 提取最后一段路径）
        final String dirName = path.basenameWithoutExtension(entity.path);
        // 匹配前缀：mipmap
        if (dirName == iconName) {
          return entity.path;
        }
      }
    }
    await for (final FileSystemEntity entity in mipmapDirs[0].list()) {
      // 3. 筛选：是目录 + 名称以 mipmap 开头
      if (entity is File) {
        // 获取文件夹名称（如 "mipmap-hdpi" → 提取最后一段路径）
        final String dirName = path.basenameWithoutExtension(entity.path);
        // 匹配前缀：mipmap
        if (dirName == iconName) {
          return entity.path;
        }
      }
    }
    return "";
  }

  Future<String> getSignInfo({String? apkPath}) async {
    String result = "";
    apkPath ??= mApkPath;
    String keyToolPath = getKeyToolPath();
    String jarPath = getApktoolInJarPath();
    if (apkPath.isNotEmpty) {
      Process process = await Process.start(
        keyToolPath,
        ['-printcert ', '-v ', '-jarfile', apkPath],
        runInShell: true,
        workingDirectory: path.dirname(jarPath),
      );
      process.stdout
          .transform(SystemEncoding().decoder)
          .listen(
            (String chunk) {
              if (chunk.trim().isNotEmpty) {
                if (chunk.contains("MD5") || chunk.contains("SHA1")) {
                  result += chunk;
                }
              }
            },
            onDone: () => print("onDone"), // 流结束时触发
            onError: (e) => print("onError： $e"),
          );
      int exitCode = await process.exitCode;
      if (exitCode != 0) {
        throw Exception("JAR执行错误：未知错误");
      }
    }
    RegExp sha1Reg = RegExp(r'SHA1.*', caseSensitive: true);
    final Match? match = sha1Reg.firstMatch(result);
    result = match!.group(0)!;
    return result;
  }

  // 获取应用内置的JRE的java.exe路径
  String getJavaPath() {
    String javaPath;
    if (isDebugMode) {
      javaPath = path.join(
        Directory.current.path,
        "windows",
        "runner",
        "assets",
        "jbr",
        "bin",
        "java.exe",
      );
    } else {
      javaPath = path.join(
        Directory.current.path,
        "assets",
        "jbr",
        "bin",
        "java.exe",
      );
    }

    return javaPath;
  }

  String getKeyToolPath() {
    String javaPath;
    if (isDebugMode) {
      javaPath = path.join(
        Directory.current.path,
        "windows",
        "runner",
        "assets",
        "jbr",
        "bin",
        "keytool.exe",
      );
    } else {
      javaPath = path.join(
        Directory.current.path,
        "assets",
        "jbr",
        "bin",
        "keytool.exe",
      );
    }

    return javaPath;
  }

  String getApktoolInJarPath() {
    // Directory.current = exe所在目录（如：build/windows/x64/Release/runner/）
    String jarPath;
    if (isDebugMode) {
      jarPath = path.join(
        Directory.current.path,
        "windows",
        "runner",
        "assets",
        "apktool.jar",
      );
    } else {
      jarPath = path.join(Directory.current.path, "assets", "apktool.jar");
    }
    return jarPath;
  }

  String getZipAlignPath() {
    // Directory.current = exe所在目录（如：build/windows/x64/Release/runner/）
    String jarPath;
    if (isDebugMode) {
      jarPath = path.join(
        Directory.current.path,
        "windows",
        "runner",
        "assets",
        "zipalign.exe",
      );
    } else {
      jarPath = path.join(Directory.current.path, "assets", "zipalign.exe");
    }
    return jarPath;
  }

  String getSignJarPath() {
    String jarPath;
    if (isDebugMode) {
      jarPath = path.join(
        Directory.current.path,
        "windows",
        "runner",
        "assets",
        "apksigner.jar",
      );
    } else {
      jarPath = path.join(Directory.current.path, "assets", "apksigner.jar");
    }
    return jarPath;
  }

  String getPasswordInfoPath() {
    String jarPath;
    if (isDebugMode) {
      jarPath = path.join(
        Directory.current.path,
        "windows",
        "runner",
        "assets",
        "password.ini",
      );
    } else {
      jarPath = path.join(Directory.current.path, "assets", "password.ini");
    }
    return jarPath;
  }

  String getKeystorePath() {
    String jarPath;
    if (isDebugMode) {
      jarPath = path.join(
        Directory.current.path,
        "windows",
        "runner",
        "assets",
        "key.keystore",
      );
    } else {
      jarPath = path.join(Directory.current.path, "assets", "key.keystore");
    }
    return jarPath;
  }
}

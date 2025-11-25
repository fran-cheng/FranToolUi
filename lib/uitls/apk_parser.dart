import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as path;
import 'package:yaml/yaml.dart';
import 'package:xml/xml.dart';

class ApkParser {
  String mApkDecodePath = "";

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

  // 解析Assets中的yml文件
  Future<Map<String, dynamic>> parseApktoolYml({String? apktoolYmlPath}) async {
    apktoolYmlPath ??= path.join(mApkDecodePath, "apktool.yml");
    print("fran : $apktoolYmlPath");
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

  Future<String> getManifestPackageName({String? mainFestPath}) async {
    mainFestPath ??= path.join(mApkDecodePath, "AndroidManifest.xml");
    String xmlContent = File(mainFestPath).readAsStringSync().trim();
    final document = XmlDocument.parse(xmlContent);
    // Android 命名空间（必须，否则解析不到 android:xxx 属性）
    // const androidNs = 'http://schemas.android.com/apk/res/android';
    final manifestNode = document.findElements('manifest').first;
    final packageName = manifestNode.getAttribute('package');
    return packageName.toString();
  }

  /// 考虑从清单文件获取真实路径
  Future<String> getAppName({String? stringsPath}) async {
    stringsPath ??= path.join(mApkDecodePath, "res", "values", "strings.xml");
    String xmlContent = File(stringsPath).readAsStringSync().trim();
    final document = XmlDocument.parse(xmlContent);
    // Android 命名空间（必须，否则解析不到 android:xxx 属性）
    // const androidNs = 'http://schemas.android.com/apk/res/android';
    final appNameNode = document
        .findAllElements('string')
        .firstWhere(
          (node) => node.getAttribute('name') == 'app_name',
          orElse: () => throw Exception('未找到 app_name 节点'),
        );

    // 4. 获取节点文本（应用名）
    final appName = appNameNode.text.trim();
    return appName;
  }

  /// 考虑从清单文件获取真实路径
  Future<String> getIconPath() async {
    String iconPath = path.join(
      mApkDecodePath,
      "res",
      "mipmap-xxxhdpi",
      "icon.png",
    );
    return iconPath;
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
}

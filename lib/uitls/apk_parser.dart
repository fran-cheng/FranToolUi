import 'dart:io';
import 'package:path/path.dart' as path;

class ApkParser {
  var mApkDecodePath;

  // 判断当前是否是Debug模式（Flutter内置常量）
  bool get isDebugMode {
    bool inDebug = false;
    assert(inDebug = true); // assert仅在Debug模式生效
    return inDebug;
  }

  Future<String> apktoolDecode(String apkPath) async {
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
      if (true) {
        print(cmd.join(" "));
        return "";
      }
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
      process.stderr.transform(SystemEncoding().decoder).listen((String chunk) {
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
      mApkDecodePath = outputPath;
      return outputPath;
    } catch (e) {
      print("调用内置JAR失败：$e");
      return outputPath;
    }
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

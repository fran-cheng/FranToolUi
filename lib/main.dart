import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:frantool/uitls/apk_parser.dart';
import 'package:path/path.dart' as path;
import 'package:open_filex/open_filex.dart';

void main() {
  // 关键：Windows端插件初始化必须加这行
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const FranToolUi());
}

class FranToolUi extends StatelessWidget {
  const FranToolUi({super.key});

  // This widget is the root of your application.
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'FranTool Demo',
      theme: ThemeData(colorScheme: .fromSeed(seedColor: Colors.deepPurple)),
      home: const MyHomePage(title: 'Fran Apk 工具'),
    );
  }
}

class MyHomePage extends StatefulWidget {
  const MyHomePage({super.key, required this.title});

  final String title;

  @override
  State<MyHomePage> createState() => _MyHomePageState();
}

class _MyHomePageState extends State<MyHomePage> {
  String appName = "";
  String packageName = "";
  String iconPath = "";
  String signInfo = "";
  String sha1Base64 = "";
  int versionCode = 0;
  String versionName = "";
  int minSdkVersion = 0;
  int targetSdkVersion = 0;
  bool isForce = false; // 开关状
  bool waitDecode = false;
  bool waitRecode = false;
  String keyFilePath = "";
  String keyAlias = "";
  String keyPassword = "";
  String storePassword = "";
  String mApkDecodePath = "";
  String mApkOutPath = "";

  String getDefaultIconPath() {
    // Directory.current = exe所在目录（如：build/windows/x64/Release/runner/）
    if (iconPath.isEmpty) {
      iconPath = path.join(
        Directory.current.path,
        "windows",
        "runner",
        "assets",
        "icon.png",
      );
    }
    return iconPath;
  }

  Future<void> copyDate(String arg) async {
    if (arg.isEmpty) {
      showSnackBar("参数为空，无法复制", isError: true);
      return;
    }
    // 写入剪贴板
    await Clipboard.setData(ClipboardData(text: arg));
    showSnackBar("已复制：$arg");
  }

  Future<void> copyFileToClipboard(String filePath) async {
    // 1. 基础校验
    if (filePath.isEmpty) {
      showSnackBar("文件路径为空！，请先构建apk", isError: true);
      return;
    }
    final File file = File(filePath);
    if (!await file.exists()) {
      showSnackBar("文件不存在：$filePath", isError: true);
      return;
    }

    // 2. 构造 PowerShell 脚本（核心：调用 .NET API 设置文件剪贴板）
    // 注意：路径要转义，支持中文
    final String psScript =
        '''
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
\$file = New-Object System.IO.FileInfo('${filePath.replaceAll("'", "''")}')
\$files = @(\$file.FullName)
[System.Windows.Forms.Clipboard]::SetFileDropList(\$files)
''';

    try {
      // 3. 执行 PowerShell 命令
      final ProcessResult result = await Process.run(
        'powershell',
        ['-Command', psScript],
        runInShell: true, // 必须：Windows 下运行 shell 命令
      );

      // 4. 校验结果
      if (result.exitCode == 0) {
        showSnackBar(
          "已复制文件（可粘贴）：${file.path.split(Platform.pathSeparator).last}",
        );
      } else {
        showSnackBar("复制失败：${result.stderr}", isError: true);
      }
    } catch (e) {
      showSnackBar("执行异常：$e", isError: true);
    }
  }

  // 3. 修改功能：弹出输入框修改appName
  void editDate(String tag, dynamic arg, Function(dynamic) onChanged) {
    // 定义输入控制器，默认填充当前appName
    String inputText = arg.toString();
    final TextEditingController controller = TextEditingController(
      text: inputText,
    );

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text("修改$tag"),
        content: TextField(
          controller: controller,
          autofocus: true,
          // 自动聚焦
          inputFormatters: arg is int
              ? [FilteringTextInputFormatter.digitsOnly] // 仅数字输入
              : null,
          decoration: InputDecoration(
            hintText: "请输入新的$tag",
            border: OutlineInputBorder(),
          ),
          // 可选：限制输入长度
          maxLength: 50,
        ),
        actions: [
          // 取消按钮
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("取消"),
          ),
          // 确认按钮
          TextButton(
            onPressed: () {
              final String newArg = controller.text.trim();
              if (newArg.isEmpty) {
                showSnackBar("$tag不能为空", isError: true);
                return;
              }

              // 更新状态变量（刷新UI）
              setState(() {
                if (arg is int) {
                  // 校验是否为合法数字
                  final int? numValue = int.tryParse(newArg);
                  arg = numValue;
                } else {
                  arg = newArg;
                }
                onChanged(arg);
              });
              Navigator.pop(context); // 关闭对话框
              showSnackBar("修改成功：$newArg");
            },
            child: const Text("确认"),
          ),
        ],
      ),
    );
  }

  void showSnackBar(String message, {bool isError = false}) {
    if (!context.mounted) return; // 避免上下文销毁报错
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red : Colors.orange,
        duration: const Duration(seconds: 2),
        // 桌面端优化：悬浮显示，避免被遮挡
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  Future<void> signFilePicker() async {
    FilePickerResult? result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['keystore', "jks"],
    );
    if (result != null) {
      String? path = result.files.single.path;
      print('文件路径：$path'); // 验证 Windows 下是否能获取 D:/xxx/xxx.txt 这类路径
      if (path == null) {
        showSnackBar('未获取到文件路径！');
        return;
      }
      if (path.contains(' ')) {
        showSnackBar('文件路径不允许包含空格，请选择路径中无空格的文件！', isError: true);
        return; // 终止后续逻辑
      }

      setState(() {
        keyFilePath = path;
      });
    }
  }

  Future<void> openDir(String dirPath) async {
    if (!Directory(dirPath).existsSync()) {
      showSnackBar("还未解压apk", isError: true);
      return;
    }
    final result = await OpenFilex.open(dirPath);
    if (result.type == ResultType.done) {
      showSnackBar("成功打开文件夹：$dirPath");
    } else {
      showSnackBar("打开失败：${result.message}", isError: true);
    }
  }

  Future<void> buildApk(String decodePath) async {
    if (!Directory(decodePath).existsSync()) {
      showSnackBar("还未解压apk", isError: true);
      return;
    }
    if (waitDecode) {
      showSnackBar("还在解包，请稍等");
      return;
    }
    if (waitRecode) {
      showSnackBar("还在解包，请稍等");
      return;
    }
    waitRecode = true;
    //   检测是否有apk签名文件
    if (keyFilePath.isNotEmpty) {
      if (keyAlias.isEmpty || keyPassword.isEmpty) {
        showSnackBar("已配置签名，请完善签名信息");
        return;
      }
      final File keyFile = File(keyFilePath);
      File decodePasswordInitFile = File(path.join(decodePath, "password.ini"));
      String decodeKeyPath = path.join(decodePath, "key.keystore");
      String passwordStr = "$keyAlias:$keyPassword";
      decodePasswordInitFile.writeAsString(passwordStr);
      await keyFile.copy(decodeKeyPath);
    }

    deleteBuildAndDistDir(decodePath);

    String outApk = path.join(decodePath, appName + "_sign.apk");
    ApkParser apkParser = new ApkParser();
    await apkParser.apktoolBuild(context, decodePath, outApk);

    waitRecode = false;
  }

  /// 安全删除指定目录下的 build 和 dist 目录
  Future<void> deleteBuildAndDistDir(String decodePath) async {
    // 1. 构造目录路径
    Directory buildDir = Directory(path.join(decodePath, "build"));
    Directory distDir = Directory(path.join(decodePath, "dist"));

    try {
      // 2. 先检查目录是否存在，再递归删除（包含所有子文件/子目录）
      if (await buildDir.exists()) {
        await buildDir.delete(recursive: true); // recursive: true 递归删除所有内容
      } else {}

      if (await distDir.exists()) {
        await distDir.delete(recursive: true);
      } else {}
    } on FileSystemException catch (e) {
      // 捕获文件系统异常（权限不足、文件被占用、路径非法等）
    } catch (e) {
      // 捕获其他未知异常
    }
  }

  Future<void> apkFilePicker() async {
    if (waitDecode) {
      showSnackBar('正在进行解压，请稍等！');
      return;
    }
    FilePickerResult? result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['apk'],
    );
    if (result != null) {
      String? path = result.files.single.path;
      print('文件路径：$path'); // 验证 Windows 下是否能获取 D:/xxx/xxx.txt 这类路径
      if (path == null) {
        showSnackBar('未获取到文件路径！');
        return;
      }
      if (path.contains(' ')) {
        showSnackBar('文件路径不允许包含空格，请选择路径中无空格的APK文件！', isError: true);
        return; // 终止后续逻辑
      }
      waitDecode = true;
      ApkParser apkParser = new ApkParser();
      await apkParser.apktoolDecode(context, path, force: isForce);
      waitDecode = false;
      Map<String, dynamic> mapInfo = await apkParser.parseApktoolYml();

      Map<String, dynamic> manifestInfo = await apkParser.getManifestInfo();
      String labelName = manifestInfo['application']['label'];
      String icon = manifestInfo['application']['icon'];
      List<String> iconPaths = icon.replaceAll("@", "").split("/");
      appName = await apkParser.getAppName(
        name: labelName.substring(labelName.lastIndexOf('/') + 1),
      );
      iconPath = await apkParser.getIconPath(iconPaths[0], iconPaths[1]);
      signInfo = await apkParser.getSignInfo();

      setState(() {
        versionCode = mapInfo['versionInfo']['versionCode'];
        versionName = mapInfo['versionInfo']['versionName'].toString();
        minSdkVersion = mapInfo['sdkInfo']['minSdkVersion'];
        targetSdkVersion = mapInfo['sdkInfo']['targetSdkVersion'];
        packageName = manifestInfo['packageName'];
        sha1Base64 = sha1ToFacebookHash(signInfo.substring(5));
        mApkDecodePath = apkParser.mApkDecodePath;
      });
    }
  }

  String sha1ToFacebookHash(String sha1WithColon) {
    // 步骤 1：移除 SHA1 中的冒号，转为纯16进制字符串
    String sha1Hex = sha1WithColon.replaceAll(':', '').trim();

    // 步骤 2：16进制字符串转字节数组
    Uint8List sha1Bytes = _hexStringToBytes(sha1Hex);

    // 步骤 3：对字节数组做 Base64 编码（Facebook 要求的格式）
    String base64Hash = base64.encode(sha1Bytes);

    return base64Hash;
  }

  /// 辅助函数：16进制字符串转字节数组
  Uint8List _hexStringToBytes(String hex) {
    if (hex.length % 2 != 0) {
      throw ArgumentError("SHA1 16进制字符串长度必须为偶数");
    }
    Uint8List bytes = Uint8List(hex.length ~/ 2);
    for (int i = 0; i < hex.length; i += 2) {
      String hexPair = hex.substring(i, i + 2);
      bytes[i ~/ 2] = int.parse(hexPair, radix: 16);
    }
    return bytes;
  }

  // 图片展示组件
  Widget buildMax50Image() {
    getDefaultIconPath();
    return Container(
      width: 50, // 最大宽度50
      height: 50, // 最大高度50
      color: Colors.grey[100], // 可选：背景色（图片小于512时显示）
      child: Image.file(
        File(iconPath),
        // key: ValueKey(iconPath),
        fit: BoxFit.contain, // 核心：保持比例，自适应容器（不超过512）
        // 可选：图片加载失败兜底
        errorBuilder: (context, error, stackTrace) {
          return const Icon(
            Icons.image_not_supported,
            size: 50,
            color: Colors.grey,
          );
        },
      ),
    );
  }

  Widget buildEditText(
    String tag,
    dynamic arg,
    Function(dynamic) onChanged, {
    bool canClick = true,
  }) {
    return InkWell(
      onTap: canClick ? () => editDate(tag, arg, onChanged) : null,
      // 点击修改
      onLongPress: () => copyDate(arg.toString()),
      // 长按复制
      // 点击波纹效果（提升体验）
      splashColor: Colors.blue.withOpacity(0.2),
      borderRadius: BorderRadius.circular(4),
      child: Text("$tag：$arg"),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        title: Text(widget.title),
        centerTitle: true,
      ),
      body: Column(
        // alignment: Alignment.center,
        children: [
          Container(
            decoration: BoxDecoration(
              // 边框配置（颜色+宽度+样式）
              border: Border.all(
                color: Colors.blue, // 边框颜色（必填）
                width: 2, // 边框宽度（默认1.0，可选）
                style: BorderStyle
                    .solid, // 边框样式：solid(实线，默认)/dashed(虚线)/dotted(点线)
              ),
              // 可选：容器背景色（注意：不能同时用Container的color属性，否则冲突）
              // color: Colors.grey[100],
              borderRadius: BorderRadius.circular(16), // 圆角半径（单位dp，值越大越圆）
            ),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
            margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 10,
                  children: [
                    buildEditText("应用名", appName, (value) => appName = value),
                    buildEditText(
                      "包名",
                      packageName,
                      (value) => packageName = value,
                    ),
                    buildEditText(
                      "版本名",
                      versionName,
                      (value) => versionName = value,
                    ),
                    buildEditText(
                      "版本号",
                      versionCode,
                      (value) => versionCode = value,
                    ),
                    buildEditText(
                      "minSdkVersion",
                      minSdkVersion,
                      (value) => minSdkVersion = value,
                    ),
                    buildEditText(
                      "targetSdkVersion",
                      targetSdkVersion,
                      (value) => targetSdkVersion = value,
                    ),
                    buildEditText(
                      "签名",
                      signInfo,
                      (value) => signInfo = value,
                      canClick: false,
                    ),
                    buildEditText(
                      "sha1散列",
                      sha1Base64,
                      (value) => sha1Base64 = value,
                      canClick: false,
                    ),
                  ],
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  spacing: 10,
                  children: [
                    buildMax50Image(),
                    ElevatedButton(
                      onPressed: apkFilePicker,
                      child: Text("选择文件"),
                    ),
                    Row(
                      children: [
                        Text("强制解包"),
                        Switch(
                          value: isForce,
                          onChanged: (bool value) {
                            setState(() {
                              isForce = value;
                            });
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
          Container(
            decoration: BoxDecoration(
              // 边框配置（颜色+宽度+样式）
              border: Border.all(
                color: Colors.blue, // 边框颜色（必填）
                width: 2, // 边框宽度（默认1.0，可选）
                style: BorderStyle
                    .solid, // 边框样式：solid(实线，默认)/dashed(虚线)/dotted(点线)
              ),
              // 可选：容器背景色（注意：不能同时用Container的color属性，否则冲突）
              // color: Colors.grey[100],
              borderRadius: BorderRadius.circular(16), // 圆角半径（单位dp，值越大越圆）
            ),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
            margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
            child: Column(
              children: [
                Text("签名配置（不配则使用随机签名）"),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 10,
                      children: [
                        buildEditText(
                          "签名文件",
                          keyFilePath,
                          (value) => keyFilePath = value,
                          canClick: false,
                        ),
                        buildEditText(
                          "keyAlias",
                          keyAlias,
                          (value) => keyAlias = value,
                        ),
                        buildEditText(
                          "keyPassword",
                          keyPassword,
                          (value) => keyPassword = value,
                        ),
                        buildEditText(
                          "storePassword",
                          storePassword,
                          (value) => storePassword = value,
                        ),
                      ],
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      spacing: 10,
                      children: [
                        ElevatedButton(
                          onPressed: signFilePicker,
                          child: Text("签名文件"),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: Container(
        margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            ElevatedButton(
              onPressed: () => openDir(mApkDecodePath),
              child: Text("解包目录"),
            ),
            ElevatedButton(
              onPressed: () => buildApk(mApkDecodePath),
              child: Text("构建apk"),
            ),
            ElevatedButton(
              onPressed: () => copyFileToClipboard(mApkOutPath),
              child: Text("复制Apk"),
            ),
          ],
        ),
      ),
    );
  }
}

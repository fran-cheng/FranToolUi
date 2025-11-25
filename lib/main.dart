import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:frantool/uitls/apk_parser.dart';
import 'package:path/path.dart' as path;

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
  int versionCode = 0;
  String versionName = "";
  int minSdkVersion = 0;
  int targetSdkVersion = 0;
  bool isForce = false; // 开关状
  bool waitDecode = false; // 开关状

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
      // todo 获取签名文件，并要求输入 签名， 别名，key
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
      });
    }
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

  Widget buildEditText(String tag, dynamic arg, Function(dynamic) onChanged) {
    return InkWell(
      onTap: () => editDate(tag, arg, onChanged),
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
                    Text("签名:$signInfo"),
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
                        Text("强制更新"),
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
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 10,
                  children: [
                    ElevatedButton(
                      onPressed: signFilePicker,
                      child: Text("签名文件"),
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
                        Text("强制更新"),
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
        ],
      ),
    );
  }
}

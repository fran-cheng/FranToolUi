import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:frantool/uitls/apk_parser.dart';
import 'package:flutter/material.dart';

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
  Future<void> apkFilePicker() async {
    FilePickerResult? result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['apk'],
    );
    if (result != null) {
      String? path = result.files.single.path;
      print('文件路径：$path'); // 验证 Windows 下是否能获取 D:/xxx/xxx.txt 这类路径
      if (path == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('未获取到文件路径！'),
            backgroundColor: Colors.orange,
          ),
        );
        return;
      }
      if (path.contains(' ')) {
        // UI提示用户路径含空格
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('文件路径不允许包含空格，请选择路径中无空格的APK文件！'),
            backgroundColor: Colors.red,
          ),
        );
        return; // 终止后续逻辑
      }
      ApkParser apkParser = new ApkParser();
      apkParser.apktoolDecode(path);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        title: Text(widget.title),
        centerTitle: true,
      ),
      body: Stack(
        alignment: Alignment.center,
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
                    Text("应用名："),
                    Text("包名："),
                    Text("版本名："),
                    Text("版本号："),
                  ],
                ),
                ElevatedButton(onPressed: apkFilePicker, child: Text("选择文件")),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

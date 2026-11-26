mc00Flash Windows x64 便携版（免安装绿色版）使用说明
====================================================

1. 运行方法
-----------
本压缩包为 Windows 64 位（x64）免安装绿色版，无需管理员权限或写入系统注册表：

  (1) 请先将压缩包完整解压到任意具有读写权限的文件夹（例如 D:\Apps\mc00Flash）。
      请勿直接在压缩软件预览窗口内双击运行，否则可能因缺少同目录的动态库或
      data 资源目录而无法启动。
  (2) 打开解压后的目录，双击运行 mc00_flash.exe 即可启动 mc00Flash。
  (3) 请保持 mc00_flash.exe 与同目录下的 *.dll 文件及 data 文件夹结构完整。

2. 本地数据存储位置与跨设备迁移说明
-----------------------------------
重要提示：便携版的本地闪卡数据库与个人偏好设置存储在当前 Windows 系统登录用户的
应用数据目录（%APPDATA%）中，不会随便携版程序文件夹一起移动或复制。

  - 本地数据目录路径：
    %APPDATA%\com.mc00.flash\mc00Flash
    （通常对应 C:\Users\<当前用户名>\AppData\Roaming\com.mc00.flash\mc00Flash，
    内含 SQLite 闪卡数据库与本地设置文件；临时缓存位于 %LOCALAPPDATA%\com.mc00.flash\mc00Flash）

  - 升级或移动程序目录：
    直接删除旧版便携包目录并解压新版即可，%APPDATA% 下的闪卡与学习进度会自动保留。

  - 换机或跨设备迁移（Windows / macOS / Android）：
    切勿仅复制本便携版程序文件夹到新电脑（程序目录内不含闪卡数据）。
    请在原设备打开 mc00Flash，使用卡组或卡片的「导出 CSV」功能导出 UTF-8 CSV 文件，
    再在新设备的 mc00Flash 中通过「导入 CSV」恢复卡组与卡片内容。

3. 开源许可证与第三方组件声明
-----------------------------
mc00Flash 基于 GNU General Public License v3.0（GPL-3.0）开源发布。
随包根目录已附带以下法律文件，您也可在应用内「设置 -> 关于与开源许可」离线查阅：

  - LICENSE ：GNU General Public License v3.0 许可证全文
  - NOTICE  ：第三方开源组件（prism_ui、FlClash 等）及版权归属声明

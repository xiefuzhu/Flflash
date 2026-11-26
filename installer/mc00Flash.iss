; mc00Flash Windows x64 Inno Setup 6 Script
; Licensed under GNU General Public License v3.0 (GPL-3.0)

#define MyAppName "mc00Flash"
#ifndef MyAppVersion
  #define MyAppVersion "1.0.0"
#endif
#define MyAppPublisher "mc00Flash Contributors"
#define MyAppExeName "mc00_flash.exe"

#ifndef SourceBuildDir
  #define SourceBuildDir "..\build\windows\x64\runner\Release"
#endif

#ifndef OutputDirPath
  #define OutputDirPath "..\build\installer"
#endif

#define HasChineseSimplifiedIsl FileExists(AddBackslash(CompilerPath) + "Languages\ChineseSimplified.isl")

[Setup]
AppId={{D6E40F3A-7C91-4B8E-9A52-3C00F1A58013}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppVerName={#MyAppName} {#MyAppVersion}
AppPublisher={#MyAppPublisher}
AppCopyright=Copyright (C) 2026 mc00Flash Contributors. Licensed under GPL-3.0.
DefaultDirName={autopf}\{#MyAppName}
DefaultGroupName={#MyAppName}
DisableProgramGroupPage=yes
LicenseFile=..\LICENSE
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir={#OutputDirPath}
OutputBaseFilename=mc00Flash-windows-x64-setup
SetupIconFile=..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\{#MyAppExeName}
UninstallDisplayName={#MyAppName}
CloseApplications=yes
Compression=lzma2
SolidCompression=yes
WizardStyle=modern

[Languages]
#if HasChineseSimplifiedIsl
Name: "chinesesimplified"; MessagesFile: "compiler:Languages\ChineseSimplified.isl"
#else
Name: "chinesesimplified"; MessagesFile: "compiler:Default.isl"
#endif

#if !HasChineseSimplifiedIsl
[LangOptions]
LanguageName=Simplified Chinese
LanguageID=$0804
LanguageCodePage=0
DialogFontName=Microsoft YaHei UI
DialogFontSize=9
WelcomeFontName=Microsoft YaHei UI
WelcomeFontSize=14

[Messages]
SetupAppTitle=安装 - {#MyAppName}
SetupWindowTitle=安装 - %1
UninstallAppTitle=卸载
UninstallAppFullTitle=%1 卸载程序
InformationTitle=提示
ConfirmTitle=确认
ErrorTitle=错误
SetupLdrStartupMessage=即将安装 %1。是否继续？
SetupAlreadyRunning=安装程序已在运行中。
SetupAppRunningError=安装程序检测到 %1 正在运行。%n%n请先关闭所有正在运行的实例，然后点击“确定”继续，或点击“取消”退出。
UninstallAppRunningError=卸载程序检测到 %1 正在运行。%n%n请先关闭所有正在运行的实例，然后点击“确定”继续，或点击“取消”退出。
PrivilegesRequiredOverrideTitle=选择安装模式
PrivilegesRequiredOverrideInstruction=选择安装使用范围
PrivilegesRequiredOverrideText1=您可以为所有用户安装 %1（需要管理员权限），或仅为当前用户安装。
PrivilegesRequiredOverrideText2=您可以仅为当前用户安装 %1，或为所有用户安装（需要管理员权限）。
PrivilegesRequiredOverrideAllUsers=为所有用户安装(&A)
PrivilegesRequiredOverrideAllUsersRecommended=为所有用户安装（推荐）(&A)
PrivilegesRequiredOverrideCurrentUser=仅为当前用户安装(&M)
PrivilegesRequiredOverrideCurrentUserRecommended=仅为当前用户安装（推荐）(&M)
ExitSetupTitle=退出安装程序
ExitSetupMessage=安装尚未完成。如果现在退出，程序将不会被安装。%n%n您可以稍后再次运行安装程序以完成安装。%n%n确定要退出安装程序吗？
ButtonBack=< 上一步(&B)
ButtonNext=下一步(&N) >
ButtonInstall=安装(&I)
ButtonOK=确定
ButtonCancel=取消
ButtonYes=是(&Y)
ButtonYesToAll=全部是(&A)
ButtonNo=否(&N)
ButtonNoToAll=全部否(&O)
ButtonFinish=完成(&F)
ButtonBrowse=浏览(&R)...
ButtonWizardBrowse=浏览(&R)...
ButtonNewFolder=新建文件夹(&M)
ClickNext=点击“下一步”继续，或点击“取消”退出安装程序。
BeveledLabel=
WelcomeLabel1=欢迎使用 [name] 安装向导
WelcomeLabel2=本向导将在您的电脑上安装 [name/ver]。%n%n建议在继续之前关闭其他正在运行的应用程序。
WizardLicense=许可协议
LicenseLabel=请在继续前阅读以下重要许可信息。
LicenseLabel3=请仔细阅读以下许可协议（GNU GPL v3.0）。您必须接受协议条款后才能继续安装。
LicenseAccepted=我接受协议(&A)
LicenseNotAccepted=我不接受协议(&D)
WizardSelectDir=选择目标位置
SelectDirDesc=您希望将 [name] 安装在何处？
SelectDirLabel3=安装程序会将 [name] 安装到以下文件夹中。
SelectDirBrowseLabel=点击“下一步”继续。如需选择其他文件夹，请点击“浏览”。
DiskSpaceGBLabel=至少需要 [gb] GB 的可用磁盘空间。
DiskSpaceMBLabel=至少需要 [mb] MB 的可用磁盘空间。
DirExistsTitle=文件夹已存在
DirExists=文件夹：%n%n%1%n%n已存在。是否仍要安装到该文件夹？
DirDoesntExistTitle=文件夹不存在
DirDoesntExist=文件夹：%n%n%1%n%n不存在。是否创建该文件夹？
WizardSelectTasks=选择附加任务
SelectTasksDesc=需要在安装时执行哪些附加任务？
SelectTasksLabel2=请选择安装 [name] 时希望执行的附加任务，然后点击“下一步”。
WizardReady=准备安装
ReadyLabel1=安装程序已准备好在您的电脑上安装 [name]。
ReadyLabel2a=点击“安装”开始安装；如需检查或更改设置，请点击“上一步”。
ReadyLabel2b=点击“安装”开始安装。
ReadyMemoDir=目标位置：
ReadyMemoType=安装类型：
ReadyMemoGroup=开始菜单文件夹：
ReadyMemoTasks=附加任务：
WizardInstalling=正在安装
InstallingLabel=正在将 [name] 安装到您的电脑，请稍候...
FinishedHeadingLabel=正在完成 [name] 安装向导
FinishedLabelNoIcons=安装程序已在您的电脑上完成 [name] 的安装。
FinishedLabel=安装程序已在您的电脑上完成 [name] 的安装。您可以通过已安装的快捷方式启动应用程序。
ClickFinish=点击“完成”退出安装程序。
RunEntryExec=运行 %1
ConfirmUninstall=您确定要完全移除 %1 及其所有程序组件吗？
UninstallStatusLabel=正在从您的电脑移除 %1，请稍候...
UninstalledAll=%1 已成功从您的电脑移除。
UninstalledMost=%1 卸载完成。%n%n部分项目未能自动移除，您可以手动将其删除。
WizardUninstalling=卸载状态
StatusUninstalling=正在卸载 %1...

[CustomMessages]
chinesesimplified.NameAndVersion=%1 版本 %2
chinesesimplified.AdditionalIcons=附加快捷方式：
chinesesimplified.CreateDesktopIcon=创建桌面快捷方式(&D)
chinesesimplified.LaunchProgram=运行 %1
chinesesimplified.UninstallProgram=卸载 %1
#endif

[CustomMessages]
chinesesimplified.KeepUserDataPrompt=是否保留本地闪卡数据库、复习进度与个人设置（推荐保留）？%n%n应用数据目录：%1%n%n点击“是”：保留本地数据（后续重装或使用便携版可继续学习）。%n点击“否”：彻底删除上述应用数据目录中的闪卡与设置（不可恢复）。

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "{#SourceBuildDir}\{#MyAppExeName}"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#SourceBuildDir}\*"; DestDir: "{app}"; Excludes: "{#MyAppExeName}"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "..\LICENSE"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\NOTICE"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "{cm:LaunchProgram,{#StringChange(MyAppName, '&', '&&')}}"; Flags: nowait postinstall skipifsilent

[Code]
procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  AppCompanyDir: String;
  AppDataDir: String;
  LocalCompanyDir: String;
  LocalCacheDir: String;
  PromptText: String;
  KeepUserData: Boolean;
begin
  if CurUninstallStep = usUninstall then
  begin
    if not UninstallSilent then
    begin
      AppCompanyDir := ExpandConstant('{userappdata}\com.mc00.flash');
      AppDataDir := AppCompanyDir + '\mc00Flash';
      LocalCompanyDir := ExpandConstant('{localappdata}\com.mc00.flash');
      LocalCacheDir := LocalCompanyDir + '\mc00Flash';

      if DirExists(AppDataDir) or DirExists(LocalCacheDir) then
      begin
        PromptText := FmtMessage(CustomMessage('KeepUserDataPrompt'), [AppDataDir]);
        KeepUserData := MsgBox(
          PromptText,
          mbConfirmation,
          MB_YESNO or MB_DEFBUTTON1
        ) = IDYES;

        if not KeepUserData then
        begin
          if DirExists(AppDataDir) then
          begin
            DelTree(AppDataDir, True, True, True);
          end;
          if DirExists(AppCompanyDir) then
          begin
            RemoveDir(AppCompanyDir);
          end;

          if DirExists(LocalCacheDir) then
          begin
            DelTree(LocalCacheDir, True, True, True);
          end;
          if DirExists(LocalCompanyDir) then
          begin
            RemoveDir(LocalCompanyDir);
          end;
        end;
      end;
    end;
  end;
end;

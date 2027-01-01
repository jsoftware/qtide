<#
  jinstall.ps1 installs J 9.8 on Windows

  Options:
    -Path <dir>         where to install; J goes into <dir>\j9.8
                        (default %LOCALAPPDATA%\Programs, no admin rights needed)
    -Arch x64|arm64|x86 target architecture (default: auto-detected via Get-NativeArch; x86 uses x64)
    -Qt full|slim|none  which Jqt IDE to install (default full)
    -NoAddons           skip the full set of addons
    -NoShortcuts        no desktop shortcuts
    -NoStartMenu        no Start menu shortcuts

  To install J, use ONE of these ways:

  1. In PowerShell:
       irm https://www.jsoftware.com/download/j9.8/jinstall.ps1 | iex

  2. In PowerShell, with options (e.g. the slim Jqt and no desktop shortcuts):
       & ([scriptblock]::Create((irm https://www.jsoftware.com/download/j9.8/jinstall.ps1))) -Qt slim -NoShortcuts

  3. For all users, in PowerShell run as administrator:
       & ([scriptblock]::Create((irm https://www.jsoftware.com/download/j9.8/jinstall.ps1))) -Path $env:ProgramFiles

  4. From cmd.exe:
       powershell -NoProfile -c "irm https://www.jsoftware.com/download/j9.8/jinstall.ps1 | iex; exit $LASTEXITCODE"

  5. From a downloaded copy of this file:
       powershell -ExecutionPolicy Bypass -File jinstall.ps1

  Any of the options listed above can be added to 2, 3 and 5.
#>
[CmdletBinding()]
param(
  [string]$Path = $(if ($env:LOCALAPPDATA) { Join-Path $env:LOCALAPPDATA 'Programs' } else { $HOME }),
  [ValidateSet('x64', 'arm64', 'x86')][string]$Arch = '',
  [ValidateSet('full', 'slim', 'none')][string]$Qt = 'full',
  [switch]$NoAddons,
  [switch]$NoShortcuts,
  [switch]$NoStartMenu
)

# irm | iex runs this in the caller's session, so these settings are put back at the end
$savedErrorAction = $ErrorActionPreference
$savedProgress = $ProgressPreference
$savedTls = [Net.ServicePointManager]::SecurityProtocol
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue' # the progress bar slows Invoke-WebRequest down a lot
# older .NET may not offer TLS 1.2 by default
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

$Version = '9.8'
$Release = "j$Version"
$Server = 'https://www.jsoftware.com/download'
$InstallUrl = "$Server/$Release/install"

function Get-NativeArch {
  # IsWow64Process2 reports the real CPU even when PowerShell runs emulated
  $msg = 'Cannot detect the processor architecture (Windows 10 version 1709 or later is required)'
  try {
    if (-not ('JInst.Arch' -as [type])) {
      Add-Type -Namespace JInst -Name Arch -MemberDefinition @'
[DllImport("kernel32.dll")] public static extern IntPtr GetCurrentProcess();
[DllImport("kernel32.dll")] public static extern bool IsWow64Process2(IntPtr process, out ushort processMachine, out ushort nativeMachine);
'@
    }
    $procMachine = [uint16]0; $nativeMachine = [uint16]0
    $ok = [JInst.Arch]::IsWow64Process2([JInst.Arch]::GetCurrentProcess(), [ref]$procMachine, [ref]$nativeMachine)
  } catch { throw "$msg`: $($_.Exception.Message)" }
  if (-not $ok) { throw "$msg." }
  switch ($nativeMachine) {
    0x8664 { return 'x64' } # the names jsoftware's server uses
    0xAA64 { return 'arm64' }
    default { return ('unknown (0x{0:X4})' -f $nativeMachine) }
  }
}

function Test-Admin {
  ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
  ).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

# does the install folder the user chose lie inside Program Files?
function Test-SystemDir([string]$dir) {
  $fullPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($dir).TrimEnd('\') + '\'
  $sysDirs = @($env:ProgramFiles, ${env:ProgramFiles(x86)}, $env:ProgramW6432) |
      Where-Object { $_ } | ForEach-Object { $_.TrimEnd('\') + '\' }
  [bool]($sysDirs | Where-Object { $fullPath.StartsWith($_, [StringComparison]::OrdinalIgnoreCase) })
}

function New-JShortcuts([string]$target, [string]$dir, [bool]$system) {
  New-Item -ItemType Directory -Path $dir -Force | Out-Null
  $bin = Join-Path $target 'bin'
  $icons = Join-Path $bin 'icons'
  $jhsConfig = Join-Path $target 'addons\ide\jhs\config\jhs.cfg'
  $items = @(
    @{ Name = 'JQt'; Exe = 'jqt.exe'; Args = ''; Icon = 'jgreen.ico' },
    @{ Name = 'JConsole'; Exe = 'jconsole.exe'; Args = ''; Icon = 'jgray.ico' },
    @{ Name = 'JHS'; Exe = 'jconsole.exe'; Args = '~addons/ide/jhs/config/jhs.cfg'; Icon = 'jblue.ico'; Need = $jhsConfig },
    @{ Name = 'JBreak'; Exe = 'jbreak.bat'; Args = ''; Icon = 'jyellow.ico' }
  )
  $shell = New-Object -ComObject WScript.Shell
  $count = 0
  foreach ($item in $items) {
    $exe = Join-Path $bin $item.Exe
    if (-not (Test-Path -LiteralPath $exe)) { continue } # no jqt.exe with -Qt none
    if ($item.Need -and -not (Test-Path -LiteralPath $item.Need)) { continue }
    $link = $shell.CreateShortcut((Join-Path $dir "$($item.Name) $Version.lnk"))
    $link.TargetPath = $exe
    $link.Arguments = $item.Args
    # for all users leave "Start in" empty, or everyone would start in the admin's home folder
    $link.WorkingDirectory = if ($system) { '' } else { $HOME }
    $link.IconLocation = Join-Path $icons $item.Icon
    $link.Save()
    $count++
  }
  $count
}

$UninstallTemplate = @'
# uninstall.ps1 - written by jinstall.ps1
$ErrorActionPreference = 'Stop'
$Target = '__TARGET__'
$System = [bool]__SYSTEM__
$Key = '__KEY__'
$Menu = '__MENU__'

# rerun a copy from %TEMP%, so the uninstaller isn't inside the folder it deletes
if ($PSCommandPath.StartsWith($Target + '\', [StringComparison]::OrdinalIgnoreCase)) {
  $tempCopy = Join-Path ([IO.Path]::GetTempPath()) ("j-uninstall-" + [guid]::NewGuid().ToString('N').Substring(0,6) + '.ps1')
  Copy-Item -LiteralPath $PSCommandPath -Destination $tempCopy
  $psArgs = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$tempCopy`"")
  $isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
  # start it outside the J folder, or its working folder would keep the folder locked
  $workDir = [IO.Path]::GetTempPath()
  if ($System -and -not $isAdmin) { Start-Process powershell.exe -Verb RunAs -ArgumentList $psArgs -WorkingDirectory $workDir }
  else { Start-Process powershell.exe -ArgumentList $psArgs -WindowStyle Hidden -WorkingDirectory $workDir }
  exit 0
}

# step out of the J folder: PowerShell's location and the process's own current folder are separate
Set-Location ([IO.Path]::GetTempPath())
[Environment]::CurrentDirectory = [IO.Path]::GetTempPath()

Add-Type -AssemblyName System.Windows.Forms
[Windows.Forms.Application]::EnableVisualStyles() # without this the buttons look like Windows 95
# a hidden always-on-top owner keeps the message boxes from opening behind other windows
$owner = New-Object Windows.Forms.Form -Property @{ TopMost = $true; ShowInTaskbar = $false }
function Show-Box($text, $buttons, $icon) { [Windows.Forms.MessageBox]::Show($owner, $text, 'Uninstall J', $buttons, $icon) }

# a running J locks its files and would leave a half-removed install
$running = @(Get-Process -Name jqt, jconsole -ErrorAction SilentlyContinue | Where-Object {
  $exePath = $null
  try { $exePath = $_.Path } catch { }
  $exePath -and $exePath.StartsWith($Target + '\', [StringComparison]::OrdinalIgnoreCase)
})
if ($running) {
  Show-Box "J is running from`n$Target`n`nClose it and run the uninstaller again." 'OK' 'Warning' | Out-Null
  exit 1
}

$userDir = if ($System) { "each user's __RELEASE__-user folder" } else { "$env:USERPROFILE\__RELEASE__-user" }
$answer = Show-Box "Remove J?`n`nWill be deleted:`n$Target`n`nWill be kept (projects and settings):`n$userDir" 'YesNo' 'Question'
if ($answer -ne 'Yes') { exit 1 }
$errors = @()

# desktop shortcuts pointing into the J folder
$shell = New-Object -ComObject WScript.Shell
foreach ($desktop in @([Environment]::GetFolderPath('Desktop'), [Environment]::GetFolderPath('CommonDesktopDirectory'))) {
  if (-not $desktop -or -not (Test-Path -LiteralPath $desktop)) { continue }
  Get-ChildItem -LiteralPath $desktop -Filter *.lnk -ErrorAction SilentlyContinue | ForEach-Object {
    try {
      $linkTarget = $shell.CreateShortcut($_.FullName).TargetPath
      if ($linkTarget -and $linkTarget.StartsWith($Target + '\', [StringComparison]::OrdinalIgnoreCase)) { Remove-Item -LiteralPath $_.FullName -Force }
    } catch { }
  }
}

if ($Menu -and (Test-Path -LiteralPath $Menu)) { try { Remove-Item -LiteralPath $Menu -Recurse -Force } catch { $errors += $_.Exception.Message } }
if (Test-Path -LiteralPath $Target) { try { Remove-Item -LiteralPath $Target -Recurse -Force } catch { $errors += $_.Exception.Message } }
# keep the Apps entry until the folder is really gone, so the uninstall can be retried
if (-not (Test-Path -LiteralPath $Target)) { try { Remove-Item $Key -Recurse -Force -ErrorAction SilentlyContinue } catch { } }

if ($errors) { Show-Box ("Some items could not be removed (close J and try again):`n" + ($errors -join "`n")) 'OK' 'Warning' | Out-Null }
else { Show-Box 'J has been uninstalled.' 'OK' 'Information' | Out-Null }
# delete this temp copy; matched by name because %TEMP% differs if another admin answered UAC
if ((Split-Path -Leaf $PSCommandPath) -like 'j-uninstall-*.ps1') { Remove-Item -LiteralPath $PSCommandPath -Force -ErrorAction SilentlyContinue }
'@

function Get-UninstallKey([bool]$system) {
  # HKLM for all users, HKCU for the current user
  $hive = if ($system) { 'HKLM:' } else { 'HKCU:' }
  "$hive\Software\Microsoft\Windows\CurrentVersion\Uninstall\J$Version-jinstall"
}

function Register-Uninstall([string]$target, [bool]$system, [string]$menu) {
  # entry in Apps, plus uninstall.ps1 in the J folder
  $key = Get-UninstallKey $system
  $uninstaller = Join-Path $target 'uninstall.ps1'
  $sysFlag = if ($system) { '1' } else { '0' }
  $text = $UninstallTemplate.Replace('__TARGET__', $target.Replace("'", "''"))
  $text = $text.Replace('__SYSTEM__', $sysFlag).Replace('__KEY__', $key).Replace('__MENU__', $menu.Replace("'", "''")).Replace('__RELEASE__', $Release)
  # with a BOM, or Windows PowerShell misreads non-ASCII paths (PowerShell 7's -Encoding UTF8 writes none)
  [IO.File]::WriteAllText($uninstaller, $text, (New-Object Text.UTF8Encoding $true))
  $powershell = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
  New-Item -Path $key -Force | Out-Null
  $props = @{
    DisplayName = "J $Version"
    DisplayVersion = $Version
    Publisher = 'Jsoftware'
    URLInfoAbout = 'https://www.jsoftware.com'
    InstallLocation = $target
    DisplayIcon = Join-Path $target 'bin\icons\jgreen.ico'
    UninstallString = "`"$powershell`" -NoProfile -ExecutionPolicy Bypass -File `"$uninstaller`""
    InstallDate = (Get-Date -Format 'yyyyMMdd')
  }
  foreach ($name in $props.Keys) { New-ItemProperty -Path $key -Name $name -Value $props[$name] -PropertyType String -Force | Out-Null }
  foreach ($name in 'NoModify', 'NoRepair') { New-ItemProperty -Path $key -Name $name -Value 1 -PropertyType DWord -Force | Out-Null }
  Write-Host "Registered in Windows Apps (uninstaller: $uninstaller)"
}

function Install-J {
  $nativeArch = if ($PSBoundParameters.ContainsKey('Arch') -and $Arch) { $Arch.ToLowerInvariant() } else { Get-NativeArch }
  if ($nativeArch -eq 'x86') { $nativeArch = 'x64' }
  switch ($nativeArch) {
    'x64' { $zipName = "${Release}_win.zip" }
    'arm64' { $zipName = "${Release}_winarm.zip" }
    default { throw "This script only works on 64-bit Windows (x64 or ARM64), not on: $nativeArch" }
  }
  $qtKind = $Qt.ToLowerInvariant() # ValidateSet also accepts -Qt Slim; J gets the name as listed
  $addons = if ($NoAddons) { 'none' } else { 'all' }
  # Program Files needs admin rights (like /usr and root in jinstall.sh)
  $isSystem = Test-SystemDir $Path
  if ($isSystem -and -not (Test-Admin)) {
    throw "Installing to $Path requires administrator rights. Run PowerShell as administrator."
  }
  # 32-bit PowerShell sees redirected registry keys and Program Files, so the uninstaller wouldn't find its entry
  if ($isSystem -and [Environment]::Is64BitOperatingSystem -and -not [Environment]::Is64BitProcess) {
    throw "For an install for all users, use the 64-bit PowerShell, not Windows PowerShell (x86)."
  }
  if ($isSystem) {
    Write-Warning "System-wide install: later addon install/update from J will also require administrator rights."
  }
  New-Item -ItemType Directory -Path $Path -Force | Out-Null
  $parentDir = (Resolve-Path -LiteralPath $Path).ProviderPath
  $target = Join-Path $parentDir $Release
  # a running J locks its files and would leave a half-copied install
  $running = @(Get-Process -Name jqt, jconsole -ErrorAction SilentlyContinue | Where-Object {
    $exePath = $null
    try { $exePath = $_.Path } catch { }
    $exePath -and $exePath.StartsWith($target + '\', [StringComparison]::OrdinalIgnoreCase)
  })
  if ($running) {
    throw "J is running from $target ($((@($running.Name) | Sort-Object -Unique) -join ', ')). Close it and run the installer again."
  }
  # both installs would share one Apps entry, orphaning the old one
  $oldDir = (Get-ItemProperty -LiteralPath (Get-UninstallKey $isSystem) -Name InstallLocation -ErrorAction SilentlyContinue).InstallLocation
  if ($oldDir -and -not $oldDir.TrimEnd('\').Equals($target, [StringComparison]::OrdinalIgnoreCase) -and (Test-Path -LiteralPath $oldDir)) {
    throw "J $Version is already installed in $oldDir. Uninstall it first (Settings > Apps), or install to the same location."
  }
  $tempDir = Join-Path ([IO.Path]::GetTempPath()) ("jtemp." + [guid]::NewGuid().ToString('N').Substring(0, 6))
  New-Item -ItemType Directory -Path $tempDir | Out-Null
  try {
    Write-Host "Downloading $InstallUrl/$zipName ..."
    Invoke-WebRequest -Uri "$InstallUrl/$zipName" -OutFile (Join-Path $tempDir $zipName) -UseBasicParsing
    Write-Host "Extracting to $target ..."
    Expand-Archive -Path (Join-Path $tempDir $zipName) -DestinationPath $tempDir -Force # the zip contains a j9.8 folder
    # copy over any existing install, like cp -r in jinstall.sh
    New-Item -ItemType Directory -Path $target -Force | Out-Null
    Copy-Item -Path (Join-Path $tempDir "$Release\*") -Destination $target -Recurse -Force
  }
  finally {
    Remove-Item -Recurse -Force $tempDir -ErrorAction SilentlyContinue
  }
  $bin = Join-Path $target 'bin'
  $jconsole = Join-Path $bin 'jconsole.exe'
  if (-not (Test-Path -LiteralPath $jconsole)) { throw "$jconsole not found" }
  # register the uninstaller now, so a failure in a later step still leaves J removable from Apps
  $programsDir = [Environment]::GetFolderPath($(if ($isSystem) { 'CommonPrograms' } else { 'Programs' }))
  $menuDir = if ($programsDir) { Join-Path $programsDir "J $Version" } else { '' }
  try { Register-Uninstall $target $isSystem $menuDir }
  catch { Write-Warning "Could not register the uninstaller: $($_.Exception.Message)" }
  # 'false' means no shortcuts from J itself (their targets lack .exe); New-JShortcuts makes them below
  & $jconsole -js "{{ try. install y catch. exit 1 end. exit 0 }} 'system $qtKind $addons false'" |
    Tee-Object -Variable jOutput
  $exitCode = $LASTEXITCODE
  if ($exitCode -ne 0) {
    throw "jconsole exited with code $exitCode."
  }
  # J only prints failed downloads and still exits with 0, so look for its messages (from J's pacman.ijs)
  $failed = @($jOutput) -match 'Connection failed|Extraction failed|Could not download|Unable to download|Unable to install|Upgrade failed'
  if ($failed -or ($qtKind -ne 'none' -and -not (Test-Path -LiteralPath (Join-Path $bin 'jqt.exe')))) {
    throw "J could not download everything (see the messages above). Check the internet connection and run the installer again."
  }
  $lapackFile = 'libopenblas.dll'
  if ($nativeArch -eq 'x64') {
    $avx2 = ''
    try { $avx2 = & $jconsole -js "{{ try. echo 9!:56'c_avx2' catch. end. exit 0 }} ''" | Select-Object -Last 1 } catch { } # last line in case startup.ijs prints first
    if ("$avx2".Trim() -eq '1') { $lapackFile = 'libopenblas-avx2.dll' }
  }
  $lapackUrl = "$Server/lapackbin/windows/$nativeArch/$lapackFile"
  Write-Host "Downloading LAPACK ($nativeArch, $lapackFile) ..."
  $tempDll = Join-Path ([IO.Path]::GetTempPath()) ("libopenblas." + [guid]::NewGuid().ToString('N').Substring(0, 6) + '.dll')
  try {
    Invoke-WebRequest -Uri $lapackUrl -OutFile $tempDll -UseBasicParsing
    Move-Item -LiteralPath $tempDll -Destination (Join-Path $bin 'libopenblas.dll') -Force
  } catch {
    Remove-Item -LiteralPath $tempDll -Force -ErrorAction SilentlyContinue
    Write-Warning "Could not install libopenblas.dll: $($_.Exception.Message)"
  }
  if ($menuDir -and -not $NoStartMenu) {
    try {
      $count = New-JShortcuts $target $menuDir $isSystem
      Write-Host "Start menu: $count shortcuts in $menuDir"
    }
    catch { Write-Warning "Could not create Start menu shortcuts: $($_.Exception.Message)" }
  }
  $desktop = [Environment]::GetFolderPath($(if ($isSystem) { 'CommonDesktopDirectory' } else { 'Desktop' }))
  if (-not $NoShortcuts) {
    try {
      $count = New-JShortcuts $target $desktop $isSystem
      Write-Host "Desktop: $count shortcuts in $desktop"
    }
    catch { Write-Warning "Could not create desktop shortcuts: $($_.Exception.Message)" }
  }
  Write-Host ""
  Write-Host "Done: $target" -ForegroundColor Green
}

function Show-Banner {
  # J logo: 40x22 '#' cells, colours as RRGGBB
  if ([Console]::IsOutputRedirected) { Write-Host "J version $Version"; return }
  $rows = @(
    '0a090e110f1c1412221412241c182f131021121022161424221d32242034221e35151222100e1a0e0d1a1e1b321715261614270d0c1f1715253a35501613281d1a33211d351d1b2d302c4427233b17152c26223b1310251411222522382c2842201e311e1b2e241f34201b322a263e211d351b172c2c2935',
    '0c0b152b2648282148312a51241e44241e432d254c272146332a532a23482e274d2d264c2c264b2b254b2520452c274b27224624203f2621401c1632201936292040231d39221b36201935261f40221b38271f3d1f1834221b36261d39231c3a19122c221b36231e392d26472d264b2b2449332c531f1b2e',
    '1614212e284e252043272247231e411e193d2821472c254b282148241f432922472b24482c254a211b40231c41322b532822460a090f050707253636243a3a293f41273c3d223838263c3d273e40283d3e253c3d2c4243273f3f263f40284142223e3e142d2c1011100f0e162b24492720472e264d231e35',
    '0d0c181a1636262144201b3e2b254a2822442d2747262043221c41251f442721462f284d262046201b3f262044332b512d274a0f0d120e13116197955ca4a45facac5caead55a9a858acad57abad58acad56acac56aaaa5baaa95eb0af4aa4a12d8881246d660b0d0b100f17292347221b402e264e241f35',
    '0c0b141c19391814361e183a231d41211c3e312a4c241e411f1a3d1d183e322a4f2e274d1e183d261f43241e412c25482c2649100e1a100f1715181f151b224452545075764ea0a04aa2a24fa7a751a7a851a8a94ea4a54a8c8b4477772142420f131b1a1d280d0d151714252822432a2245241d431d182c',
    '0b0a11251f411b15392a24462c264b272245251f411f1a3d231d41231c3f2d264a231e41292348262045241d41322b4e332a512922462c25482d254a2c25450a060b151e1f59a4a150a7a448a2a250a8a858a1a152888a1c8680183a370b060d352e532e274c2f294d332c51251e402a23482922461f1a2e',
    '0b0a12292343221c3e231d402924482d264b2e274d272143241e40211b3f221c412520432b25492b254b1c173c272146362d55292246322a503d335e221d3d06040717222356a4a34da4a24aa2a24ba5a6619f9f5e7b7b18817c16383515101a312b4d312a51292345251f4320193e2e274d2c26491a1526',
    '0a09102c26491f193d251e44201a3e292349261f442821451a15362721453029501f193c2721442b2548201b3d29214831295030284d322a50251e4124204109070b17232355a3a14ca2a153a9a94da7a85b9c9d5d7d8421858215383509060c292345322b5130284f2f2750261f422821482d264c181524',
    '0f0d15272245251f44211c3e2d274d262045211a3e252041231e421c173a201b3e251f43362e582922472d264b2c264a30284f2d254c2a24482a24482e28480402051a242558a5a548a1a249a1a247a2a25e9ea15b7b831d87841133300d09102b25472922462c254c3129512b2346352c542a234a0e0c18',
    '09080e1c1736231d40272146282349282246231d402d264e211d401e193c201b3e292248241e43251f42241d40332a552e264d2a234b1f193f2e2750322b4e0f0d121d292a59a6a84ea6a84fa5a74da6a75d9a9d627f841f89831233300d0911282345262045262145221d432c264b2b244b352d551c1929',
    '06050c1a16342822462d264e251f4629234a2922442c2445241d3c1912301a1433211c40211c422d264c2822462821462922472c244a2d254d2e274f2b2647110e131b262757a5a64aa5a64aa3a448a3a45e9d9f6280831d847d1333300b070e272345251f44201b3e1b173a29244a221d3f2e29501d192a',
    '0f0e16262143241f421f1a3e231f3c1d1a2b0e1e200b24240d25260a1f210e1f200e0b181f1a38282248231e43231d4228224a251e44292347302952221d3c0504061723235ba9a94ba3a34aa2a249a4a462a2a2658084237e78153632050107262244221d43211c421e193f282348262145231e420f0e1a',
    '0b0a11221d3d262141282344100e1a050201325b5d2f8a882c8f8c2a908d187c76113a3610141919152e201c411f1b3e221d41251f45211b40221d431d1837040205121b1b519d9b4aa19f49a09e47a3a15b9d9d657d8122807911332e09050b1c1738201b3f221d41201b3f221d41251f46241f46231e33',
    '060509201c3a2b264713101b1e2124556b7353858c4f9c9f4ba4a4499e9f458a8927857e0d201c110d1b1b163b251f461d183d1f1a3e1c173b272147292342050307141d1d559f9e47a09e4ca1a14ca4a25c9b9b627c7f20847e1538340705091f1a3c1f1a3e231d3f1e193e1f1b40252047201b401c182b',
    '0505091e1a39241f4315111c1a252659a4a9469fa24ba1a44ba2a3469c9e4da1a21d86810b1d1a0e0a191f1a3d292247211b3e1f1a3f231e41272145251f40040206121a1956a1a04ea5a4489f9e4ba2a161a0a0607b7e1b817d103431060208241e421b163a1a15381d183d1e193d171336242043141221',
    '06060a1714331e193d0d0a18191a1c51686c4c8d8f4aa1a3449b9c439a9c4aa0a32d81801024230e0c151b152f292447221e431d193e211d421a163917122b090b0f16282858a5a54aa2a14ba19f50a09f5d9797597a7e20696810282808050e1b17381e19382d2940292536312d3b2622302f2b39100e12',
    '0404081b17351f1a3e1f1a3b110f1c0000004d62645a9fa249a2a3439c9e489d9e609396537c7e254445122b2a0c071211091a120b1c0d071709040f1426253f605f457e7d4da4a447a1a053a9a75e9695578184236d6d0507050e0d181a1737181437171236191436242032393539302c2f3e3b3d171617',
    '08070c201c392621461a16391d1a371412241b1a1d42535354888a54a2a34ca3a44aa2a4589b9d518b8d4c84821b4b48134a451248451248451e4e4c4e7c795d8f8d55949355a4a258a6a15e9a955a8b88375a5a1029290e0d161411251f1a3a201b3d1c1735201c312b2832322e32322f33353236131314',
    '06060a241f40251f441a1536211d40221e4115112e0c08181f1f233c4a4a30504f4f828554a0a354a8aa57a4a551aaa94caba852afab4eada948a9a558a5a3659fa05b94974b7776384e4b2749471f33321a1a1b2d292c302d352d29322d2a312b272f312e34353135363337322f333331353432361b1a1c',
    '0404081d19381a1539201b3f1a1539272246231e4218143715112b0c081a150f1f2121252b383b233d3f223d3f284445243f3f2a4544284342244240264242323a3b263133152c2c19171d17141a1f1c23343138312e362f2c342f2b342c29303430363531372d2930272429302e35312f3634323819191c',
    '08070c1d19362a23492923491e1a3d1f1a3e231e44171237262145242044231d41201b3a1e193716102b17112d181330100b25150e2b160f2c1d15321a14301a153116112c18132d23203f1e1b3b1e1a3a1714331f1b3b272141211c3b1c1736272140191632231f3f1e1836241f3d201b38231d3b13111d',
    '0101030c0b160c0a16100d1b171424232035110f1c1a17291310210706151e1c2f27243c1c192d13112712102417142c121023201b36100d230e0b220f0d2219162e0e0c1c0b092116122f1815311e1b35141128201c361f1a39110c2727223f120f2c0b092213102b1f1b3a2722412520421e1b3b0a0914'
  )
  $ansi = $false
  try {
    if (-not ('JInst.Con' -as [type])) {
      Add-Type -Namespace JInst -Name Con -MemberDefinition @'
[DllImport("kernel32.dll")] public static extern IntPtr GetStdHandle(int h);
[DllImport("kernel32.dll")] public static extern bool GetConsoleMode(IntPtr h, out uint m);
[DllImport("kernel32.dll")] public static extern bool SetConsoleMode(IntPtr h, uint m);
'@
    }
    $handle = [JInst.Con]::GetStdHandle(-11); $mode = [uint32]0
    if ([JInst.Con]::GetConsoleMode($handle, [ref]$mode)) {
      $ansi = (($mode -band 4) -ne 0) -or [JInst.Con]::SetConsoleMode($handle, $mode -bor 4) # 4 = ENABLE_VIRTUAL_TERMINAL_PROCESSING (ANSI colours)
    }
  } catch { $ansi = $false }
  if (-not $ansi) { Write-Host "J version $Version"; return }
  $esc = [char]27
  Write-Host ''
  foreach ($row in $rows) {
    $line = New-Object Text.StringBuilder '   '
    for ($i = 0; $i -lt $row.Length; $i += 6) {
      $rgb = $row.Substring($i, 6)
      [void]$line.Append("$esc[38;2;$([Convert]::ToInt32($rgb.Substring(0,2),16));$([Convert]::ToInt32($rgb.Substring(2,2),16));$([Convert]::ToInt32($rgb.Substring(4,2),16))m#")
    }
    [void]$line.Append("$esc[0m")
    [Console]::WriteLine($line.ToString())
  }
  Write-Host ''
  Write-Host "   version $Version"
  Write-Host ''
}

$status = 0
try {
  Show-Banner
  Install-J
}
catch {
  Write-Host ""
  Write-Host "ERROR: $($_.Exception.Message)" -ForegroundColor Red
  $status = 1
}
finally {
  $ErrorActionPreference = $savedErrorAction
  $ProgressPreference = $savedProgress
  [Net.ServicePointManager]::SecurityProtocol = $savedTls
}
# exit only under -File; under irm | iex it would close the window
if ($PSCommandPath) { exit $status } else { $global:LASTEXITCODE = $status }


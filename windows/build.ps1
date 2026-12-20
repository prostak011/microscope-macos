$ErrorActionPreference='Stop'
Set-Location "$PSScriptRoot/.."
$csc="$env:WINDIR/Microsoft.NET/Framework64/v4.0.30319/csc.exe"
function Compile-Source {
  & $csc /nologo /unsafe /optimize+ /r:System.Drawing.dll /r:System.Windows.Forms.dll @args
  if ($LASTEXITCODE) {throw "C# compilation failed"}
}
New-Item -ItemType Directory -Path package,package/source,package/source/Sources | Out-Null
Copy-Item afsrc/Sources/Core,afsrc/Sources/Video,afsrc/Sources/Video.DirectShow package/source/Sources -Recurse
Copy-Item afsrc/License.txt,afsrc/Copyright.txt,afsrc/lgpl-3.0.txt,afsrc/gpl-3.0.txt package/source
Copy-Item windows/* package/source
Copy-Item windows/README.txt package
Compile-Source /target:library /out:package/AForge.dll @((Get-ChildItem afsrc/Sources/Core -Filter *.cs -Recurse).FullName)
Compile-Source /target:library /out:package/AForge.Video.dll /r:package/AForge.dll @((Get-ChildItem afsrc/Sources/Video -Filter *.cs -Recurse).FullName)
Compile-Source /target:library /out:package/AForge.Video.DirectShow.dll /r:package/AForge.dll /r:package/AForge.Video.dll @((Get-ChildItem afsrc/Sources/Video.DirectShow -Filter *.cs -Recurse).FullName)
Compile-Source /codepage:65001 /target:winexe /platform:x64 /win32icon:windows/Scope.ico /out:package/Microscope.exe /r:package/AForge.dll /r:package/AForge.Video.dll /r:package/AForge.Video.DirectShow.dll "$PSScriptRoot\Scope.cs"
Compress-Archive -Path package/* -DestinationPath Microscope-1.0.0-windows-x64.zip
Expand-Archive Microscope-1.0.0-windows-x64.zip -DestinationPath check
$p=Start-Process ./check/Microscope.exe -ArgumentList '--test' -PassThru
if (!$p.WaitForExit(60000)) {throw 'timeout'}
Get-Content check/result.txt
if ($p.ExitCode -ne 0) {throw 'test failed'}

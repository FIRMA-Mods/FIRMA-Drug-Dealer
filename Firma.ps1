[CmdletBinding()]
param(
 [ValidateSet('install','uninstall','check','rollback')][string]$Mode='install',
 [string]$Target='',
 [ValidateSet('pt','en','es','fr','ru','pl','de','it')][string]$Language,
 [switch]$Yes,
 [switch]$Detect
)
$ErrorActionPreference='Stop'
$ErrorView='NormalView'
$codes=@('pt','en','es','fr','ru','pl','de','it')
if(!$Language){
 $id=Read-Host "FIRMA 2.6.3    1 Português    2 English    3 Español    4 Français    5 Русский    6 Polski    7 Deutsch    8 Italiano"
 $Language=if($id -match '^[1-8]$'){$codes[[int]$id-1]}else{'pt'}
}
$index=[array]::IndexOf($codes,$Language)
function Say([string]$pt,[string]$en,[string]$es,[string]$fr,[string]$ru,[string]$pl,[string]$de,[string]$it){@($pt,$en,$es,$fr,$ru,$pl,$de,$it)[$index]}
$label=@{
 install=(Say 'Instalar ou atualizar' 'Install or update' 'Instalar o actualizar' 'Installer ou mettre à jour' 'Установить или обновить' 'Zainstaluj lub zaktualizuj' 'Installieren oder aktualisieren' 'Installa o aggiorna')
 uninstall=(Say 'Desinstalar' 'Uninstall' 'Desinstalar' 'Désinstaller' 'Удалить' 'Odinstaluj' 'Deinstallieren' 'Disinstalla')
 check=(Say 'Verificar' 'Verify' 'Verificar' 'Vérifier' 'Проверить' 'Sprawdź' 'Überprüfen' 'Verifica')
 rollback=(Say 'Restaurar a última operação' 'Undo last operation' 'Deshacer la última operación' 'Annuler la dernière opération' 'Отменить последнее действие' 'Cofnij ostatnią operację' 'Letzten Vorgang rückgängig machen' 'Annulla ultima operazione')
}
$badPath=Say 'Caminho inválido' 'Invalid path' 'Ruta no válida' 'Chemin invalide' 'Неверный путь' 'Nieprawidłowa ścieżka' 'Ungültiger Pfad' 'Percorso non valido'
$badFile=Say 'Arquivo ausente ou alterado' 'File missing or modified' 'Archivo ausente o modificado' 'Fichier absent ou modifié' 'Файл отсутствует или изменён' 'Brak pliku lub plik zmieniony' 'Datei fehlt oder wurde geändert' 'File mancante o modificato'
$close=Say 'Feche o jogo primeiro' 'Close the game first' 'Cierra el juego primero' 'Fermez le jeu' 'Сначала закройте игру' 'Najpierw zamknij grę' 'Spiel zuerst schließen' 'Chiudi prima il gioco'
$none=Say 'Sem backup desta instalação' 'No backup for this installation' 'Sin copia de esta instalación' 'Aucune sauvegarde de cette installation' 'Нет резервной копии' 'Brak kopii zapasowej' 'Keine Sicherung vorhanden' 'Nessun backup disponibile'
$invalid=Say 'Selecione a pasta do jogo com o VISE configurado' 'Select the game folder with VISE configured' 'Selecciona la carpeta del juego con VISE configurado' 'Sélectionnez le dossier du jeu avec VISE configuré' 'Выберите папку игры с настроенным VISE' 'Wybierz folder gry ze skonfigurowanym VISE' 'Spielordner mit eingerichtetem VISE wählen' 'Seleziona la cartella del gioco con VISE configurato'
$utf=New-Object System.Text.UTF8Encoding($false)
function FileHash($file){
 if([IO.File]::Exists($file)){$alg=[Security.Cryptography.SHA256]::Create();try{return [BitConverter]::ToString($alg.ComputeHash([IO.File]::ReadAllBytes($file))).Replace("-","")}finally{$alg.Dispose()}}
 if([IO.Directory]::Exists($file)){throw "$badPath - $file"}
 return '-'
}
function Resolve-SafeChild($root,$rel){
 if(!$rel -or [IO.Path]::IsPathRooted($rel) -or $rel -match '[:*?"<>|]' ){throw "$badPath - $rel"}
 $here=$root
 foreach($part in ($rel -split '[/\\]')){
    if(!$part -or $part -in '.','..','.data' -or $part -match '[. ]$'){throw "$badPath - $rel"}
    $here=[IO.Path]::Combine($here,$part)
    if([IO.File]::Exists($here) -or [IO.Directory]::Exists($here)){
        if([IO.File]::GetAttributes($here) -band [IO.FileAttributes]::ReparsePoint){throw "$badPath - $here"}
    }
 }
 $dest=[IO.Path]::GetFullPath($here)
 if(!$dest.StartsWith($root.TrimEnd('\')+'\',[StringComparison]::OrdinalIgnoreCase)){throw $badPath}
 return $dest
}
function Get-FirmaFolders {
 $seen=@{}
 $places=@([Environment]::GetFolderPath('Desktop'),"$HOME\Games","$HOME\Downloads",'C:\Games','D:\Games','E:\Games',(Split-Path $PSScriptRoot))
 foreach($place in $places){
    if(!$place -or !(Test-Path -LiteralPath $place -PathType Container)){continue}
    $todo=@($place)
    foreach($depth in 0..3){
        $next=@()
        foreach($candidate in $todo){
            if($seen[$candidate]){continue}
            $seen[$candidate]=$true
            if(Test-Path -LiteralPath "$candidate\vise.ini" -PathType Leaf){$candidate;continue}
            if($depth -ge 3){continue}
            foreach($folder in Get-ChildItem -LiteralPath $candidate -Directory -ErrorAction SilentlyContinue){
                if($folder.Attributes -band [IO.FileAttributes]::ReparsePoint){continue}
                if($folder.Name -match 'vodka|larp|pengvin|victory|bogdy|gta|^bin$|^versions?$|^builds?$|^runtime$|^v?\d+\.|vesper|cnf|^xmem$'){ $next+=$folder.FullName }
            }
        }
        $todo=$next
    }
 }
}
function Read-State($file){if([IO.File]::Exists($file)){return ([IO.File]::ReadAllText($file)|ConvertFrom-Json)}}
function Write-State($file,$data){
 $tmp=$file+'.'+[guid]::NewGuid().ToString('N')
 [IO.File]::WriteAllText($tmp,(ConvertTo-Json -InputObject $data -Depth 9 -Compress),$utf)
 if([IO.File]::Exists($file)){$prev=$file+"."+[guid]::NewGuid();[IO.File]::Replace($tmp,$file,$prev);[IO.File]::Delete($prev)}else{[IO.File]::Move($tmp,$file)}
}
$allowed='^(plugins/drug-inv\.asi|scripts/(lib/)?(drug_|firma_)[a-zA-Z0-9_]+\.luau|scripts/(drug_[a-zA-Z0-9_-]+\.(png|wav)|drug_sounds/(call|text)\.wav|firma(_sans)?\.png|firma_sans_LICENSE\.txt))$'
function Get-Managed($name){
 if($name -notmatch $allowed -or $name -eq 'scripts/lib/firma_dev.luau'){throw "$badPath - $name"}
 $top,$rest=$name -split '/',2
 Resolve-SafeChild $root ($dirs[$top]+'/'+$rest)
}
function Save-Blob($from,$hash){
 if($hash -eq '-'){return}
 if($hash -notmatch '^[0-9A-F]{64}$'){throw $badFile}
 $to=Resolve-SafeChild $store ('files/'+$hash)
 if(![IO.File]::Exists($to)){[IO.File]::Copy($from,$to,$false)}
 if((FileHash $to) -ne $hash){throw "$badFile - $to"}
}
function Restore-Blob($name,$hash){
 $to=Get-Managed $name
 if($hash -eq '-'){
    if([IO.File]::Exists($to)){Remove-Item -LiteralPath $to -Force}
    return
 }
 if($hash -notmatch '^[0-9A-F]{64}$'){throw $badFile}
 $from=Resolve-SafeChild $store ('files/'+$hash)
 if((FileHash $from) -ne $hash){throw "$badFile - $from"}
 [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($to))
 [IO.File]::Copy($from,$to,$true)
 if((FileHash $to) -ne $hash){throw "$badFile - $name"}
}
function Assert-Closed {
 foreach($proc in Get-Process -ErrorAction SilentlyContinue){
    if($proc.Path -and [IO.Path]::GetDirectoryName($proc.Path) -eq $root -and $proc.Name -notmatch 'launcher|installer|powershell'){throw $close}
 }
}
$lock=$null
try {
 Write-Host ('FIRMA   /   2.6.3     '+$label[$Mode]) -ForegroundColor Cyan
 if(!$Target -or $Detect){
    $list=@(Get-FirmaFolders | Sort-Object -Unique)
    for($i=0;$i -lt $list.Count;$i++){Write-Host ("[" + ($i+1) + "] " + $list[$i])}
    if($Detect){exit 0}
    if($Yes){throw $invalid}
    $choice=Read-Host (Say "Digite o número ou cole a pasta do executável" "Enter a number or paste the executable folder" "Introduce el número o la carpeta del ejecutable" "Numéro ou dossier de l’exécutable" 'Введите номер или путь к папке игры' 'Podaj numer lub ścieżkę folderu gry' 'Nummer oder Pfad zum Spielordner eingeben' 'Inserisci il numero o incolla il percorso del gioco')
    if($choice -match '^\d+$' -and [int]$choice -ge 1 -and [int]$choice -le $list.Count){$Target=$list[[int]$choice-1]}else{$Target=$choice.Trim('"')}
 }
 if(!$Target){throw $invalid}
 $item=Get-Item -LiteralPath $Target
 if(!$item.PSIsContainer){$item=$item.Directory}
 if(!(Test-Path -LiteralPath "$($item.FullName)\vise.ini") -and (Test-Path -LiteralPath "$($item.FullName)\bin\vise.ini")){$item=Get-Item -LiteralPath "$($item.FullName)\bin"}
 if(!$item.Parent -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)){throw $badPath}
 $root=$item.FullName
 if($root -match '([\\/])\.data([\\/]|$)'){throw $badPath}
 $dirs=@{scripts='scripts';plugins='plugins'}
 $store=Resolve-SafeChild $root '.firma-backup'
 $meta=Resolve-SafeChild $store 'state.json'
 $journal=Resolve-SafeChild $store 'pending.json'
 $undo=Resolve-SafeChild $store 'undo.json'
 $ini=Resolve-SafeChild $root 'vise.ini'
 if(![IO.File]::Exists($ini) -and $Mode -notin 'uninstall','rollback'){throw $invalid}
 if([IO.File]::Exists($ini)){
    foreach($line in [IO.File]::ReadAllLines($ini)){
        if($line -match '^\s*(plugins|scripts)_dir\s*=\s*([^#;]+)'){
            $key=$Matches[1];$value=$Matches[2].Trim().Trim('"').Replace('\','/').TrimEnd('/') -replace '^\./',''
            if($value -match '^\.firma-' -or !$value){throw $badPath}
            $null=Resolve-SafeChild $root $value
            $dirs[$key]=$value
        }
        if($Mode -in 'install','check' -and $line -match '^\s*enable_overlay\s*=\s*(false|0)\b'){throw 'VISE - enable_overlay = true'}
    }
 }
 if($dirs.scripts -eq $dirs.plugins){throw $badPath}
 $state=Read-State $meta
 if($state){
    foreach($key in 'scripts','plugins'){
        if($Mode -in 'uninstall','rollback'){$dirs[$key]=$state.dirs.$key}
        if($dirs[$key] -ne $state.dirs.$key){throw $badPath}
    }
 }
 Write-Host $root
 if($Mode -in 'check','install'){
   foreach($f in 'vise_core.dll',($dirs.plugins+'/vise-luau.asi'),($dirs.plugins+'/vise-vfs.asi'),($dirs.plugins+'/vise-textures.asi')){
       if(![IO.File]::Exists((Resolve-SafeChild $root $f))){throw "$invalid - $f"}
   }
   $v=Read-State (Resolve-SafeChild $root 'vise-bundle.json')
   if($v.target_build -and $v.target_build -ne '1.0.2.1'){throw 'GTA VI 1.0.2.1'}
   if($v.version -ne '1.0.1'){Write-Warning 'VISE 1.0.1 / GTA VI 1.0.2.1'}
 }
 if($Mode -eq 'check'){
   if(!$state.files){throw $none}
   foreach($file in $state.files){
      if((FileHash (Get-Managed $file.name)) -ne $file.after){throw "$badFile - $($file.name)"}
   }
   Write-Host ("OK - "+$state.files.Count) -ForegroundColor Green
   exit 0
 }
 Assert-Closed
 if(!$Yes){
    $answer=Read-Host (Say 'Confirma? [S/N]' 'Continue? [Y/N]' '¿Confirmar? [S/N]' 'Confirmer ? [O/N]' 'Продолжить? [Д/Н]' 'Kontynuować? [T/N]' 'Fortfahren? [J/N]' 'Confermi? [S/N]')
    if($answer -notmatch '^[syodдtj]$'){exit 1}
 }
 [void][IO.Directory]::CreateDirectory((Resolve-SafeChild $store 'files'))
 $lock=[IO.File]::Open((Resolve-SafeChild $store 'lock'),'OpenOrCreate','ReadWrite','None')
 if([IO.File]::Exists($journal) -and $Mode -ne 'rollback'){throw 'Restaurar.bat'}
 if($Mode -eq 'rollback'){
    $recovery=[IO.File]::Exists($journal)
    $last=if($recovery){Read-State $journal}else{Read-State $undo}
    if(!$last){throw $none}
    foreach($key in 'scripts','plugins'){$dirs[$key]=$last.dirs.$key}
    foreach($file in $last.steps){
       $now=FileHash (Get-Managed $file.name)
       if($now -ne $file.after -and $now -ne $file.before){throw "$badFile - $($file.name)"}
    }
    foreach($file in $last.steps){Restore-Blob $file.name $file.before}
    Write-State $meta $last.state
    if($recovery){Remove-Item -LiteralPath $journal -Force}else{Remove-Item -LiteralPath $undo -Force}
 }else{
    $old=@{}
    if(!$state){$state=[pscustomobject]@{dirs=$dirs;files=@()}}
    foreach($f in $state.files){
       if((FileHash (Get-Managed $f.name)) -ne $f.after){throw "$badFile - $($f.name)"}
       $old[$f.name]=$f
    }
    $desired=@{}
    if($Mode -eq 'install'){
        foreach($line in [IO.File]::ReadAllLines("$PSScriptRoot\FIRMA.sha256")){
            $sum,$name=$line -split '  ',2
            $null=Get-Managed $name
            $from=Resolve-SafeChild $PSScriptRoot ('FIRMA/'+$name)
            if((FileHash $from) -ne $sum){throw "$badFile - $name"}
            if($name -eq 'scripts/lib/firma_default_language.luau'){
                $from=Resolve-SafeChild $store 'language.tmp'
                [IO.File]::WriteAllText($from,('return "'+$Language+'"'+[char]10),$utf)
                $sum=FileHash $from
            }
            Save-Blob $from $sum
            $desired[$name]=$sum
        }
        foreach($required in 'scripts/drug_menu.luau','scripts/drug_trap.luau','plugins/drug-inv.asi','scripts/lib/firma_desk.luau'){if(!$desired[$required]){throw "$badFile - $required"}}
    }elseif(!$old.Count){throw $none}
    $steps=@();$files=@()
    foreach($name in (@($old.Keys)+@($desired.Keys)|Sort-Object -Unique)){
        $to=Get-Managed $name
        $now=FileHash $to
        $original=if($old[$name]){$old[$name].original}else{$now}
        $after=if($desired[$name]){$desired[$name]}else{$original}
        if($desired[$name]){$files+=@{name=$name;original=$original;after=$after}}
        if($now -eq $after){continue}
        Save-Blob $to $now
        $steps+=@{name=$name;before=$now;after=$after}
    }
    Write-Host (Say "Arquivos a alterar" "Files to change" "Archivos a modificar" "Fichiers à modifier" 'Будет изменено файлов' 'Pliki do zmiany' 'Zu ändernde Dateien' 'File da modificare') $steps.Count
    if(!$steps.Count -and $state.files.Count -eq $files.Count){Write-Host "OK";exit 0}
    Assert-Closed
    $job=@{dirs=$dirs;state=$state;steps=$steps}
    Write-State $journal $job
    try{
       foreach($f in $steps){Restore-Blob $f.name $f.after}
       Write-State $meta @{dirs=$dirs;files=$files}
       Write-State $undo $job
       Remove-Item -LiteralPath $journal -Force
    }catch{
       foreach($f in $steps){Restore-Blob $f.name $f.before}
       Write-State $meta $state
       Remove-Item -LiteralPath $journal -Force
       throw
    }
 }
 Write-Host (Say "Pronto. Progresso preservado." "Done. Progress preserved." "Listo. Progreso conservado." "Terminé. Progression conservée." 'Готово. Прогресс сохранён.' 'Gotowe. Postępy zachowane.' 'Fertig. Spielfortschritt erhalten.' 'Fatto. Progressi conservati.') -ForegroundColor Green
 exit 0
}catch{
 Write-Host $_.Exception.Message -ForegroundColor Red
 exit 2
}finally{if($lock){$lock.Dispose()}}




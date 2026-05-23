# Task 3 — SSH key setup on Windows (PowerShell)
# Sets up passwordless SSH auth and passwordless git push via SSH key.
# Usage: .\setup_ssh.ps1 -RemoteUser user -RemoteHost 192.168.1.10
param(
    [Parameter(Mandatory)][string]$RemoteUser,
    [Parameter(Mandatory)][string]$RemoteHost,
    [string]$KeyPath = "$env:USERPROFILE\.ssh\id_ed25519",
    [string]$GitRemote = ""      # optional: git@github.com:user/repo.git
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function Write-Step([string]$msg) { Write-Host "`n==> $msg" -ForegroundColor Cyan }

# ── 1. Generate key if absent ──────────────────────────────────────────────
Write-Step "Generating SSH key (Ed25519)"
if (-not (Test-Path $KeyPath)) {
    ssh-keygen -t ed25519 -C "$RemoteUser@$RemoteHost" -f $KeyPath -N '""'
    Write-Host "Key created: $KeyPath"
} else {
    Write-Host "Key already exists: $KeyPath  (skipping keygen)"
}

# ── 2. Copy public key to remote server ────────────────────────────────────
Write-Step "Copying public key to $RemoteUser@$RemoteHost"

# Read without BOM — Windows 'type' и Get-Content могут добавить EF BB BF в начало,
# что тихо ломает authorized_keys (SSH игнорирует ключ без ошибок).
$bytes = [System.IO.File]::ReadAllBytes("$KeyPath.pub")
if ($bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) {
    $bytes = $bytes[3..($bytes.Length - 1)]
}
$pubKey = [System.Text.Encoding]::UTF8.GetString($bytes).Trim()

$remoteCmd = "mkdir -p ~/.ssh && chmod 700 ~/.ssh && echo '$pubKey' >> ~/.ssh/authorized_keys && chmod 600 ~/.ssh/authorized_keys"
ssh "${RemoteUser}@${RemoteHost}" $remoteCmd
Write-Host "Public key installed on remote."

# ── 3. Test passwordless login ─────────────────────────────────────────────
Write-Step "Testing passwordless SSH login"
$result = ssh -o BatchMode=yes -o StrictHostKeyChecking=accept-new "${RemoteUser}@${RemoteHost}" "echo OK"
if ($result -eq "OK") {
    Write-Host "SUCCESS — passwordless SSH works." -ForegroundColor Green
} else {
    Write-Host "FAILED — check ~/.ssh/authorized_keys on the server." -ForegroundColor Red
}

# ── 4. Git SSH key (for GitHub / remote repos) ────────────────────────────
Write-Step "Configuring git SSH key"
$gitKeyPath = "$env:USERPROFILE\.ssh\id_ed25519_git"
if (-not (Test-Path $gitKeyPath)) {
    ssh-keygen -t ed25519 -C "git-key" -f $gitKeyPath -N '""'
    Write-Host "Git SSH key created: $gitKeyPath"
}

# Add to ssh-agent
Start-Service ssh-agent -ErrorAction SilentlyContinue
ssh-add $gitKeyPath

$pubKeyGit = Get-Content "$gitKeyPath.pub"
Write-Host "`nAdd this public key to GitHub → Settings → SSH keys:`n"
Write-Host $pubKeyGit -ForegroundColor Yellow

# Optional: configure SSH config for git host
$sshConfig = "$env:USERPROFILE\.ssh\config"
$configEntry = @"

Host github.com
  HostName github.com
  User git
  IdentityFile $gitKeyPath
  IdentitiesOnly yes
"@

if (-not (Test-Path $sshConfig) -or -not (Select-String -Path $sshConfig -Pattern "github.com" -Quiet)) {
    Add-Content $sshConfig $configEntry
    Write-Host "Added GitHub entry to $sshConfig"
}

if ($GitRemote) {
    Write-Step "Testing git push (dry run)"
    & git remote set-url origin $GitRemote
    & git push --dry-run
}

Write-Host "`nDone." -ForegroundColor Green

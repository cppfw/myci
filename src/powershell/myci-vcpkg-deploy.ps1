param(
    [Parameter(Mandatory=$True)]
    [String]
    $Repo,

    [Parameter(Mandatory=$True)]
    [String]
    $PortDir,

    [Parameter(Mandatory=$False)]
    [String]
    $GitUsername = $env:MYCI_GIT_USERNAME,

    [Parameter(Mandatory=$False)]
    [String]
    $GitPassword = $env:MYCI_GIT_PASSWORD
)

function error([String]$message) {
    Write-Host "ERROR: $message" -ForegroundColor Red
    exit 1
}

if (!$Repo) { error "required option is not given: -Repo" }
if (!$PortDir) { error "required option is not given: -PortDir" }
if (!$GitUsername) { error "MYCI_GIT_USERNAME is not set" }
if (!$GitPassword) { error "MYCI_GIT_PASSWORD is not set" }

# parse reponame
$repo_parts = $Repo -split '/'
if ($repo_parts.Length -ne 2 -or !$repo_parts[0] -or !$repo_parts[1]) { error "-Repo option expects '<owner>/<repo>', got '$Repo'" }
$owner = $repo_parts[0]
$repo = $repo_parts[1]

Write-Host "Deploying to vcpkg github repo"
Write-Host "owner: $owner, repo: $repo"

# clean if needed
if (Test-Path -Path $repo) { Remove-Item -Recurse -Force -Path $repo }

Write-Host "clone vcpkg repo from github"
# pass the password via GIT_ASKPASS instead of embedding it in the URL
$askpassPath = Join-Path $PSScriptRoot "..\bash\myci-git-askpass.sh"
$env:GIT_ASKPASS = $askpassPath.Replace("\", "/")
git clone "https://$GitUsername@github.com/$owner/$repo.git"
if ($LASTEXITCODE -ne 0) { error "'git clone' failed" }

Write-Host "copy port files to the repo"
New-Item -ItemType Directory -Force -Path "$repo/ports" | Out-Null
Copy-Item -Path $PortDir -Destination "$repo/ports" -Recurse -Force

Write-Host "commit port to the git repo"
Push-Location $repo
git config user.email "unknown@unknown.com"
git config user.name "MYCI vcpkg deploy script"
git add ports/
git commit --message="add new port"

Write-Host "update vcpkg repo versions database"
vcpkg --x-builtin-ports-root=./ports --x-builtin-registry-versions-dir=./versions x-add-version --all --verbose
if ($LASTEXITCODE -ne 0) { error "'x-add-version --all' failed" }

Write-Host "commit updated versions database"
git add .
git commit --message="update versions database"

Write-Host "push vcpkg repo"
git push
if ($LASTEXITCODE -ne 0) { error "'git push' failed" }
Pop-Location

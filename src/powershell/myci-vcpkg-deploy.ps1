param(
    [Parameter(Mandatory=$False)]
    [switch]
    $Help,

    [Parameter(Mandatory=$False)]
    [String]
    $Repo,

    [Parameter(Mandatory=$False)]
    [String]
    $PortDir,

    [Parameter(Mandatory=$False)]
    [String]
    $GitPassword = $env:MYCI_GIT_PASSWORD
)

# we want exit immediately if any command fails and we want error in piped commands to be preserved
$ErrorActionPreference = "Stop"

# Script for quick deployment to vcpkg github repo. Mirrors myci-deploy-vcpkg.sh.

function error([String]$message) {
    Write-Host "ERROR: $message" -ForegroundColor Red
    exit 1
}

function usage() {
    Write-Host "Usage:"
    Write-Host "  myci-vcpkg-deploy.ps1 -Repo <repo-name> -PortDir <vcpkg-port-dir>"
    Write-Host " "
    Write-Host "Options:"
    Write-Host "  -Repo        repository on github, with owner part."
    Write-Host "  -PortDir     path to vcpkg package port directory, the one which contains portfile.cmake."
    Write-Host " "
    Write-Host "GitHub access token should be in MYCI_GIT_PASSWORD environment variable."
    Write-Host " "
    Write-Host "Example:"
    Write-Host "  myci-vcpkg-deploy.ps1 -Repo cppfw/vcpkg-repo -PortDir vcpkg/overlay/myport"
}

if ($Help) {
    usage
    exit 0
}

Write-Host "Deploying to vcpkg github repo"

if (!$Repo) { error "-Repo option is not given" }
if (!$PortDir) { error "-PortDir option is not given" }

# parse reponame
$repo_parts = $Repo -split '/'
if ($repo_parts.Length -ne 2 -or !$repo_parts[0] -or !$repo_parts[1]) { error "-Repo option expects '<owner>/<repo>', got '$Repo'" }

$owner = $repo_parts[0]
$repo = $repo_parts[1]

Write-Host "owner: $owner, repo: $repo"

# clean if needed
if (Test-Path -Path $repo) { Remove-Item -Recurse -Force -Path $repo }

if (!$GitPassword) { error "MYCI_GIT_PASSWORD is not set" }

# send the token as an Authorization header (not embedded in the URL) via
# git's http.extraheader, which is the same mechanism actions/checkout uses;
# this avoids relying on GIT_ASKPASS, which does not work reliably on windows
$AuthHeader = "AUTHORIZATION: basic " + [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes("x-access-token:$GitPassword"))

Write-Host "clone vcpkg repo from github"
git -c credential.helper= -c "http.extraheader=$AuthHeader" clone "https://github.com/$owner/$repo.git"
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
# only the deployed port is expected to change: all other ports are already
# registered in the versions database, so --all adds nothing for them
vcpkg --x-builtin-ports-root=./ports --x-builtin-registry-versions-dir=./versions x-add-version --all
if ($LASTEXITCODE -ne 0) { error "'x-add-version' failed" }

Write-Host "commit updated versions database"
git add .
git commit --message="update versions database"

Write-Host "push vcpkg repo"
git -c credential.helper= -c "http.extraheader=$AuthHeader" push
if ($LASTEXITCODE -ne 0) { error "'git push' failed" }

Pop-Location

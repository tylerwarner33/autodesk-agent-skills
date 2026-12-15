<#
.SYNOPSIS
	Checks CHANGELOG.md and the version of each plugin, and that a pull request
	adds a new version for each plugin that it changes, and for no other plugin.

.DESCRIPTION
	Used by .github/workflows/pr-validation.yml. The format is in
	.agents/rules/changelog.md.

	1. The format. The file starts with '# Changelog'. Each section heading is
	   '## [<plugin> x.y.z] - yyyy-MM-dd', one section for each new version of a
	   plugin. The versions of one plugin go down from the top, and a date is not
	   newer than the date above it or in the future. Each section has one or more
	   subsections, in this order: Breaking, Added, Changed, Fixed, Removed,
	   Security. Each subsection has one or more '- ' entries.
	   The oldest sections are '## [x.y.z] - yyyy-MM-dd', with no plugin name. They
	   are from the time when all plugins had one version. No new one can be added.
	2. The 'version' in each plugins/<plugin>/.claude-plugin/plugin.json is the
	   newest version of that plugin in CHANGELOG.md. A plugin with no section of
	   its own has the newest version with no plugin name. Claude Code updates an
	   installed plugin only when that version changes.
	3. With -BaseRef: each plugin with a changed file has exactly one new section on
	   top of the sections of BaseRef, and no other plugin has one. The version is
	   the next one of that plugin: a Breaking entry bumps the major version, an
	   Added entry the minor version, and other entries the patch version. A new
	   plugin starts at 1.0.0. A renamed plugin ('renames' in marketplace.json)
	   continues the version of its old name. A removed plugin has a last section.
	   The README.md in .claude-plugin/ and in skills/ has only notes for the people
	   who work on the plugin, so a change to it needs no version.

	Writes GitHub Actions workflow commands, so errors show on the run summary and
	on the pull request.

.PARAMETER SourcesDirectory
	The repository root.

.PARAMETER BaseRef
	The commit to compare HEAD with. In a pull request run, HEAD is the merge
	commit that GitHub makes, and 'HEAD^1' is the target branch. Without this
	parameter, steps 1 and 2 run (ex. a manual run). To run step 3 locally,
	use 'origin/main'.
#>
[CmdletBinding()]
param(
	[Parameter(Mandatory)]
	[string]$SourcesDirectory,
	[string]$BaseRef
)

$ErrorActionPreference = 'Stop'
$errors = 0
# .NET resolves a relative path from the process folder, not from the PowerShell location.
$SourcesDirectory = (Resolve-Path -LiteralPath $SourcesDirectory).Path
$file = 'CHANGELOG.md'
$subsections = @('Breaking', 'Added', 'Changed', 'Fixed', 'Removed', 'Security')
$headingFormat = '## [<plugin> x.y.z] - yyyy-MM-dd'
$manifestFile = '.claude-plugin/plugin.json'
$marketplaceFile = '.claude-plugin/marketplace.json'
# These files do not change what a plugin does for a user.
$noVersionFiles = '^plugins/[^/]+/(\.claude-plugin|skills)/README\.md$'

function Write-PipelineError { param($msg) Write-Host "::error::$msg"; $script:errors++ }

# Returns the text of a file in a commit, or $null when the commit does not have it.
function Get-FileAtRef {
	param([string]$Ref, [string]$RelativePath)
	$text = & git -C $SourcesDirectory show "${Ref}:$RelativePath" 2>$null
	if ($LASTEXITCODE -ne 0) { return $null }
	return $text -join "`n"
}

# Returns the version after $Version for a section with the subsections $Subs.
function Get-NextVersion {
	param([version]$Version, [string[]]$Subs)
	if ($Subs -ccontains 'Breaking') { return [version]::new($Version.Major + 1, 0, 0) }
	if ($Subs -ccontains 'Added')    { return [version]::new($Version.Major, $Version.Minor + 1, 0) }
	return [version]::new($Version.Major, $Version.Minor, $Version.Build + 1)
}

$path = Join-Path $SourcesDirectory $file
if (-not (Test-Path -LiteralPath $path)) {
	Write-PipelineError "$file does not exist."
	exit 1
}
$lines = @((Get-Content -LiteralPath $path -Raw -Encoding UTF8) -split '\r?\n')

# --- 1. Format ----------------------------------------------------------------------
if ($lines[0] -cne '# Changelog') { Write-PipelineError "${file}:1: the first line must be '# Changelog'." }

$sections = New-Object System.Collections.Generic.List[object]   # Line, Heading, Plugin, Version, Date, and Subs of each '## '.
$section = $null; $sub = $null; $subIndex = -1; $entries = 0; $subLine = 0
$lastOf = @{}   # The last section of each plugin. The key '' is for a section with no plugin name.
$latest = [datetime]::UtcNow.Date.AddDays(1)   # A developer east of UTC can be one day ahead.

# Reports an empty subsection or section when the next heading or the end is reached.
function Close-Subsection { if ($script:sub -and $script:entries -eq 0) { Write-PipelineError "${file}:$($script:subLine): '### $($script:sub)' has no '- ' entry." } }
function Close-Section {
	Close-Subsection
	if ($script:section -and $script:section.Subs.Count -eq 0) {
		Write-PipelineError "${file}:$($script:section.Line): '$($script:section.Heading)' has no subsection."
	}
}

for ($i = 1; $i -lt $lines.Count; $i++) {
	$n = $i + 1
	$line = $lines[$i]
	if ($line -cmatch '^## ') {
		Close-Section
		$section = $null; $sub = $null; $subIndex = -1; $entries = 0
		$date = [datetime]::MinValue
		if ($line -cnotmatch '^## \[(?:([a-z0-9]+(?:-[a-z0-9]+)*) )?(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)\] - (\d{4}-\d{2}-\d{2})$' -or
			-not [datetime]::TryParseExact($Matches[5], 'yyyy-MM-dd', [cultureinfo]::InvariantCulture, 'None', [ref]$date)) {
			Write-PipelineError "${file}:${n}: '$line' must be '$headingFormat' (ex. '## [aps-documentation 1.2.0] - 2026-10-20')."
			continue
		}
		$plugin = "$($Matches[1])"
		$version = [version]::new([int]$Matches[2], [int]$Matches[3], [int]$Matches[4])
		if ($plugin -and $lastOf.ContainsKey('')) {
			Write-PipelineError "${file}:${n}: '$line' is below a section with no plugin name. Put it above those sections."
		}
		if ($lastOf.ContainsKey($plugin) -and $version -ge $lastOf[$plugin].Version) {
			Write-PipelineError "${file}:${n}: version $version must be lower than $($lastOf[$plugin].Version) above it. The newest version is first."
		}
		if ($sections.Count -gt 0 -and $date -gt $sections[$sections.Count - 1].Date) {
			Write-PipelineError "${file}:${n}: the date $($date.ToString('yyyy-MM-dd')) is newer than the date of the section above it."
		}
		if ($date -gt $latest) { Write-PipelineError "${file}:${n}: '$line' has a date in the future." }
		$section = [pscustomobject]@{ Line = $n; Heading = $line; Plugin = $plugin; Version = $version; Date = $date; Subs = (New-Object System.Collections.Generic.List[string]) }
		$sections.Add($section)
		$lastOf[$plugin] = $section
	}
	elseif ($line -cmatch '^### ') {
		Close-Subsection
		$entries = 0; $subLine = $n
		$name = $line.Substring(4).Trim()
		$index = [array]::IndexOf($subsections, $name)
		if (-not $section) { Write-PipelineError "${file}:${n}: '$line' is not in a '$headingFormat' section." }
		if ($index -lt 0) {
			Write-PipelineError "${file}:${n}: '$line' is not a known subsection. Use: $($subsections -join ', ')."
		} elseif ($index -le $subIndex) {
			Write-PipelineError "${file}:${n}: '$line' is out of order or a repeat. The order is: $($subsections -join ', ')."
		}
		$sub = $name; $subIndex = [math]::Max($subIndex, $index)
		if ($section) { $section.Subs.Add($name) }
	}
	elseif ($line -cmatch '^- ') {
		if (-not $sub) { Write-PipelineError "${file}:${n}: the entry is not under a '### ' subsection." }
		$entries++
	}
	elseif ($line -cmatch '^#') {
		Write-PipelineError "${file}:${n}: '$line' is not a known heading. Use '$headingFormat' and '### <subsection>'."
	}
}
Close-Section
if ($sections.Count -eq 0) {
	Write-PipelineError "$file has no '$headingFormat' section."
	exit 1
}
Write-Host "Checked: $file format ($($sections.Count) sections)"

# --- 2. The version of each plugin ---------------------------------------------------
$versions = @{}   # The version of each plugin in the working folder.
$manifests = @(Get-ChildItem -Path (Join-Path $SourcesDirectory "plugins/*/$manifestFile") -File)
if ($manifests.Count -eq 0) { Write-PipelineError "No plugin has a $manifestFile." }
foreach ($manifestPath in $manifests) {
	$plugin = $manifestPath.Directory.Parent.Name
	$relative = "plugins/$plugin/$manifestFile"
	$versions[$plugin] = "$((Get-Content -LiteralPath $manifestPath.FullName -Raw -Encoding UTF8 | ConvertFrom-Json).version)"
	$newest = $sections | Where-Object Plugin -CEQ $plugin | Select-Object -First 1
	if (-not $newest) { $newest = $sections | Where-Object Plugin -CEQ '' | Select-Object -First 1 }
	if (-not $newest) {
		Write-PipelineError "$file has no section for the plugin '$plugin'. Add '## [$plugin x.y.z] - <today>'."
	} elseif ($versions[$plugin] -cne "$($newest.Version)") {
		Write-PipelineError "$relative has version '$($versions[$plugin])', but the newest version of '$plugin' in $file is $($newest.Version). Use the same version in both."
	}
	Write-Host "Checked: $relative version ($($versions[$plugin]))"
}

# --- 3. The pull request adds the next version of each plugin that it changes --------
if ($BaseRef) {
	$null = & git -C $SourcesDirectory rev-parse --verify --quiet "$BaseRef^{commit}"
	if ($LASTEXITCODE -ne 0) {
		Write-PipelineError "Cannot find the base commit '$BaseRef'. The checkout needs 'fetch-depth: 2' or more."
		exit 1
	}

	# The new sections are the ones on top of the sections of the target branch.
	$baseHeadings = @(("$(Get-FileAtRef $BaseRef $file)" -split '\r?\n') -cmatch '^## ')
	$newCount = $sections.Count - $baseHeadings.Count
	$kept = @($sections | Select-Object -Skip ([math]::Max($newCount, 0)) | ForEach-Object Heading)
	if ($newCount -lt 0 -or ($kept -join "`n") -cne ($baseHeadings -join "`n")) {
		Write-PipelineError "The sections of $file on the target branch must stay as they are, with each new section on top of them. If another pull request merged first, move your sections to the top."
		exit 1
	}
	$newSections = @($sections | Select-Object -First $newCount)

	# No rename detection: a file that moves to another plugin changes both plugins.
	$changedFiles = @(& git -C $SourcesDirectory diff --name-only --no-renames $BaseRef -- plugins)
	if ($LASTEXITCODE -ne 0) {
		Write-PipelineError "Cannot compare the plugins with '$BaseRef'."
		exit 1
	}
	$changed = @($changedFiles | Where-Object { $_ -cnotmatch $noVersionFiles } |
		ForEach-Object { if ($_ -cmatch '^plugins/([^/]+)/') { $Matches[1] } } | Sort-Object -Unique)

	$renames = (Get-Content -LiteralPath (Join-Path $SourcesDirectory $marketplaceFile) -Raw -Encoding UTF8 | ConvertFrom-Json).renames
	$oldNames = @{}   # The old name of each renamed plugin.
	if ($renames) { foreach ($rename in $renames.PSObject.Properties) { if ($rename.Value) { $oldNames["$($rename.Value)"] = $rename.Name } } }

	$bumpRule = 'a Breaking entry bumps the major version, an Added entry the minor version, and other entries the patch version'
	foreach ($plugin in $changed) {
		# The old name of a renamed plugin needs no section. Its new name has the section.
		if (-not $versions.ContainsKey($plugin) -and $oldNames.ContainsValue($plugin)) { continue }

		$own = @($newSections | Where-Object Plugin -CEQ $plugin)
		if ($own.Count -ne 1) {
			Write-PipelineError "This pull request changes the plugin '$plugin', so $file must have exactly one new '## [$plugin x.y.z] - <today>' section, not $($own.Count) ($bumpRule). Set the same version in the manifests of '$plugin' - see .agents/rules/changelog.md."
			continue
		}

		$baseManifest = Get-FileAtRef $BaseRef "plugins/$plugin/$manifestFile"
		if (-not $baseManifest -and $oldNames.ContainsKey($plugin)) {
			$baseManifest = Get-FileAtRef $BaseRef "plugins/$($oldNames[$plugin])/$manifestFile"
		}
		if ($baseManifest) {
			$baseVersion = [version]($baseManifest | ConvertFrom-Json).version
			$expected = Get-NextVersion $baseVersion $own[0].Subs
			$reason = "the version on the target branch is $baseVersion, and $bumpRule"
		} else {
			$expected = [version]'1.0.0'
			$reason = 'a new plugin starts at 1.0.0'
		}
		if ($own[0].Version -ne $expected) {
			Write-PipelineError "The new version of '$plugin' must be $expected, not $($own[0].Version): $reason."
		} else {
			Write-Host "Checked: this pull request adds $plugin $expected"
		}
	}
	foreach ($section in $newSections) {
		if ($section.Plugin -cnotin $changed) {
			Write-PipelineError "${file}:$($section.Line): '$($section.Heading)' is not for a plugin that this pull request changes. Remove the section, and the new version in the manifests."
		}
	}
	if ($changed.Count -eq 0) { Write-Host 'Checked: this pull request changes no plugin, so it needs no new version' }
}

if ($errors -gt 0) { exit 1 }

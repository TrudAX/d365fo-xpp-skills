<#
  Adds a bar with the page URL above a browser screenshot, so that a shared screenshot shows
  which environment and company it came from.
  Usage: .\Add-UrlBar.ps1 -Image <in.jpg|png> -Url <page URL> [-Out <out.png>]
  Pass the tab's real URL at the time of the screenshot, as the browser tool reports it.
  A URL longer than the bar is cut at the end ("...").
#>
param(
    [Parameter(Mandatory)] [string] $Image,
    [Parameter(Mandatory)] [string] $Url,
    [string] $Out
)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$Image = (Resolve-Path -LiteralPath $Image).ProviderPath
if (-not $Out) { $Out = [IO.Path]::ChangeExtension($Image, $null).TrimEnd('.') + '-url.png' }
$Out = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Out)
if ($Out -eq $Image) { throw 'Out must be another file than Image.' }

$barHeight = 44
$source = [System.Drawing.Image]::FromFile($Image)
$bitmap = New-Object System.Drawing.Bitmap $source.Width, ($source.Height + $barHeight)
$graphics = [System.Drawing.Graphics]::FromImage($bitmap)
try {
    $graphics.SmoothingMode = 'AntiAlias'
    $graphics.TextRenderingHint = 'ClearTypeGridFit'
    $graphics.Clear([System.Drawing.Color]::FromArgb(223, 225, 229))

    # rounded address field
    $field = New-Object System.Drawing.Rectangle 12, 7, ($source.Width - 24), ($barHeight - 14)
    $diameter = 28
    $path = New-Object System.Drawing.Drawing2D.GraphicsPath
    $path.AddArc($field.X, $field.Y, $diameter, $field.Height, 90, 180)
    $path.AddArc(($field.Right - $diameter), $field.Y, $diameter, $field.Height, 270, 180)
    $path.CloseFigure()
    $graphics.FillPath([System.Drawing.Brushes]::White, $path)

    $font = New-Object System.Drawing.Font 'Segoe UI', 11
    $grey = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(95, 99, 104))
    $graphics.DrawString('URL:', $font, $grey, 26, 12)
    $format = New-Object System.Drawing.StringFormat
    $format.FormatFlags = 'NoWrap'
    $format.Trimming = 'EllipsisCharacter'
    $area = New-Object System.Drawing.RectangleF 66, 12, ($source.Width - 66 - 26), 24
    $graphics.DrawString($Url, $font, [System.Drawing.Brushes]::Black, $area, $format)
    $graphics.DrawImage($source, 0, $barHeight, $source.Width, $source.Height)
    $bitmap.Save($Out, [System.Drawing.Imaging.ImageFormat]::Png)
}
finally {
    $graphics.Dispose(); $bitmap.Dispose(); $source.Dispose()
}
"Saved $Out"

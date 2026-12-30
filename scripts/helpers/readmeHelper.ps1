# This README has one row with a button per file type.
function getReadme {
    $cells = foreach ($download in $downloads) {
        "<td valign=`"top`"><a href=`"$appURL/releases/download/$tag/$($download.File)`"><img src=`"https://raw.githubusercontent.com/fosterbarnes/res/main/btn/$($download.Kind).svg`" width=`"180`" height=`"auto`" alt=`"$($download.File)`"/></a></td>"
    }
    $parts = [IO.File]::ReadAllText($readme) -split '(<!-- (?:End )?Quick Reference -->)'
    if ($parts.Count -ne 5) { throw 'The README needs one pair of Quick Reference markers.' }
    $newLine = $parts[0].Contains("`r`n") ? "`r`n" : "`n"
    $parts[2] = @('', '<table border="0">', '<tbody>', '<tr>') + $cells + @('</tr>', '</tbody>', '</table>', '') -join $newLine
    -join $parts
}

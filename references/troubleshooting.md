# Troubleshooting

| Problem | Do this |
|---|---|
| "running scripts is disabled" | `Set-ExecutionPolicy -Scope Process Bypass -Force` in the same shell. It changes only this window |
| Add-Type or syntax errors | You are in `pwsh`. Use `powershell.exe` (5.1) |
| Cannot connect to Photoshop, `0x80080005` | Photoshop is starting, shows a dialog, or another version is open. Look at its window. Ask the user to close a dialog or their other version, never close it yourself |
| Photoshop runs as administrator | The agent and Photoshop must run with the same rights |
| "already open in Photoshop" | The user has this file open. Ask them to close it |
| New camera's RAW does not open | Camera Raw is too old for it. Ask the user to update it, or to convert to DNG |
| Masks or crop in the wrong place | The file does not store its orientation, or positions were measured on a cropped picture. Measure on neutral, uncropped renders |
| "The crop cuts a protected area" | Widen the crop or correct `keep`. Do not delete `keep` to get past it |
| Colors differ when the user opens the RAW copy | The LUT is only in the JPEG. Load the `.cube` as Color Lookup |
| A photo cannot be replaced in delivery | It is open in a viewer. Close it and run `publish.ps1` again |
| "Select Subject" is slow or poor | In Photoshop: Preferences > Image Processing > Select Subject. The cloud setting sends the picture to Adobe, so that is the user's choice |
| No sky found | Photoshop sees none. Use a `linear` mask |
| "No settings in ..." | The settings file is empty or has neither `base` nor `photos`. The script that wrote it probably failed. Write it again before you render |
| "Another session is using Photoshop" | Wait, it continues by itself. After 30 minutes it stops: ask the user whether another session hangs |
| "Wrong masks, nothing was rendered" | Each line names the photo, the mask and the field. Positions are single fractions, not pixels and not lists |
| A render looks exactly like the original | Read the first line of the render: photos listed with "the shared ones only" have no settings of their own |
| Your own PowerShell helper gives odd values | Names ignore case: `$R` and `$r` are one variable. `[Math]::Max(0, 0.3)` rounds to a whole number, write `0.0` |
| Interrupted batch | Run the same `render.ps1` command with `-Resume` |
| "No PSD that matches the finished photo" | The photo was rendered again without `-Psd`. Render it with `-Psd` once more |
| "masks are missing" when publishing | The folder holds a test render made with `-NoMasks` or `-SkipMask`. Publish from the folder with the full render |
| PSD cannot be saved | It is open in Photoshop, the disk is full, or it would be over 2 GB. Ask the user to close it, or render only the photos that need one |
| Disk fills up | `<work>` holds a copy of each RAW per render folder. Delete the work folders you created after delivery |

To check the installation: `tests\run-tests.ps1`, and with Photoshop `tests\run-tests.ps1 -WithPhotoshop`.

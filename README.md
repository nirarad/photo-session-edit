# Photo session edit

A skill that lets an AI agent edit a whole photo session in Adobe Camera Raw and Photoshop, the way a retoucher works with a client.

1. It asks for your photos, your references and the direction you want.
2. It studies the references and extracts their look as a LUT.
3. It edits a few pilot photos and waits for your approval.
4. It edits the rest, with an independent reviewer looking for faults.
5. It delivers copies. Your originals are never changed.

For portraits, landscapes, and people in landscapes or cities. It handles color, natural skin tone, light balance between people, straightening and safe cropping. Layered PSD files, background light, haze, light beams and Photoshop generative fill are available, but only if you ask for them.

## What you need

- Windows 10 or 11 (Windows PowerShell 5.1 is included)
- Adobe Photoshop with Camera Raw. The newest installed version is used
- An AI agent that can run commands on your computer and look at images

Nothing else to install. No Python, no API keys.

## Install

Download this repository (Code > Download ZIP) or clone it. The folder must be named `photo-session-edit` (the ZIP adds `-main`, remove it). Put it where your agent looks for skills:

| Agent | Folder |
|---|---|
| Claude Code | `%USERPROFILE%\.claude\skills\photo-session-edit` |
| OpenAI Codex | `%USERPROFILE%\.agents\skills\photo-session-edit` |
| Gemini CLI | `%USERPROFILE%\.gemini\skills\photo-session-edit` or `.agents\skills` |
| GitHub Copilot | `%USERPROFILE%\.copilot\skills\photo-session-edit` |
| Any other agent | Anywhere. Tell it: *Read SKILL.md in this folder and follow it* |

Folders checked in December 2026. Products change, so see your agent's documentation if the skill is not found. The skill follows the open [Agent Skills](https://agentskills.io/specification) format. It has been used in practice with Claude only.

Check the installation in Windows PowerShell:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tests\run-tests.ps1 -WithPhotoshop
```

## Use

Tell your agent: *Edit my photo session.* It will ask the rest.

## Good to know

- **Formats**: RAW files that your Camera Raw version supports, plus DNG, JPEG and TIFF. Results are full-size sRGB JPEGs. Ask for PSD if you also want layered 16-bit files.
- **Time**: about 2 to 10 seconds per photo for rendering, plus the agent's work.
- **Privacy**: editing runs on your computer. Your AI agent sees the pictures it looks at, under its provider's terms. Generative fill sends a photo to Adobe.
- **Tested**: stage portraits from Fujifilm RAW files, JPEG, and drawn test pictures, with Photoshop 2025. Landscapes, other camera makers' RAW files and DNG are supported but have not been tested on real sessions yet. The generative fill script was tested without sending a photo to Adobe. Reports are welcome.
- Each edit keeps its settings file, LUT and RAW copies with adjustable masks, so you can continue by hand in Camera Raw, or in Photoshop if you ask for PSD files.

## What is inside

- `SKILL.md`: the flow
- `references/`: questionnaire, LUT, skin, landscape, cropping, review, effects, generative fill, settings, troubleshooting
- `scripts/`: the tools
- `tests/`: self-test with drawn pictures
- `AGENTS.md`: entry point for agents without skill support

MIT license. Not affiliated with Adobe. Adobe, Photoshop and Camera Raw are trademarks of Adobe.

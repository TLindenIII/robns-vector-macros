# Robn's Vector Macros

<img src="Media/Logo.png" alt="Robn's Vector Macros logo" width="120">

A local visual macro icon search and editor for World of Warcraft: Forever
(interface 16001).

## Screenshots

![Vector Macros editing a Shadowforge Flame Keeper targeting macro with a lit torch icon selected from a torch search](Screenshots/torch-macro.png)

Search for a torch and choose a matching icon for your Shadowforge Flame Keeper targeting macro.

## Installation

Extract the release ZIP so that the `VectorMacros` folder is inside
`World of Warcraft/_forever_/Interface/AddOns`, then enable the addon.

## In game

Open with `/vm` or `/vectormacros`, or select **Robn's Vector Macros** from the
minimap add-on compartment.

- Pick an account-wide or character macro, or click **+ New**.
- Enter a description such as `a flaming skull`, `red potion`,
  `a blue lightning bolt` or `crossed swords` in **Find an icon**.
  A blank search browses the complete available icon picker. A numerical
  search jumps to an exact file ID.
- Click a result to assign it to the draft. Enter the macro name and commands,
  then save. Use **Place on bar** or drag a macro from the list to an action bar.

The addon shows the number of current client macro icons with image embeddings.
`/vm audit` refreshes that inventory and records unmatched positive FileDataIDs
in the addon's SavedVariables on your next logout or reload.

## Local search

The included index was generated on WoW Forever 1.60.1 build 71542 using
OpenAI CLIP ViT-B/32. It contains real image embeddings for 30,454 locally
available icon images and 12,137 English query terms/phrases. Of the 30,510
named icon candidates present in the build's CASC root, 56 were encrypted
and could not be decoded. The live macro picker, including its spellbook
icons, is enumerated at runtime. New and custom textures remain selectable.

The CLIP image and text vectors have been projected to 96 principal components
and quantized. The local query encoder combines term and phrase vectors with a
small filename relevance boost. This gives approximate natural-language
retrieval without a companion process, API key, network connection, or a full
neural network inside WoW. Search work is scheduled in short slices while the
window is open. Original icon images are drawn from the game client.

`Data.lua` is a generated data table. Every packed vector character encodes a
signed quantized numerical component as its byte value minus 79. The scales
and decoding logic are visible in `Data.lua` and `Search.lua`; the generator
in `tools/build_index.py` reproduces the index from local build inputs.

Only these files are needed in the installed `VectorMacros` folder:

- `VectorMacros.toc`
- `Data.lua`
- `Search.lua`
- `Macros.lua`
- `UI.lua`
- `Media/Logo.tga`

The release also includes `LICENSE` and `THIRD_PARTY_NOTICES.md`.

## Rebuilding

The development-only `tools/build_index.py` accepts the WoW install location,
a community listfile, a common English word list, and the official OpenAI
CLIP ViT-B/32 checkpoint. It requires Python, PyTorch, OpenAI CLIP, Pillow and
NumPy. An NVIDIA GPU is helpful for the initial image encoding.

Place the community listfile at `.build/listfile.csv` and the official
checkpoint at `.build/ViT-B-32.pt`. The default English vocabulary is checked
in at `tools/english-words.txt` under its upstream CC BY 3.0 terms.

```powershell
python tools/build_index.py --wow "F:\World of Warcraft"
```

Use `--extra-ids` with a text file of unmatched file IDs to include additional
local textures. The build writes `Data.lua` and `index-stats.json`.
The Lua 5.1 smoke test is `tests/smoke.lua`.

Sources and build inputs:

- [OpenAI CLIP](https://github.com/openai/CLIP)
- [WoW community listfile](https://github.com/wowdev/wow-listfile)
- [CASC reader from hastecraft/forever-icons](https://github.com/hastecraft/forever-icons), MIT license in `tools/CASCREADER-LICENSE.txt`
- [Common English vocabulary](https://github.com/david47k/top-english-wordlists), CC BY 3.0

The original game icon artwork belongs to Blizzard Entertainment and remains
inside the game installation.

## License and release history

Robn's original addon code is released under the [MIT License](LICENSE).
See [third-party notices](THIRD_PARTY_NOTICES.md) for data provenance and
applicable terms, and [CHANGELOG.md](CHANGELOG.md) for release history.
World of Warcraft is a trademark of Blizzard Entertainment.

## Releasing updates

Update the TOC `Version` and add a matching new section at the top of `CHANGELOG.md`. Commit and push the changes to `main`, then create and push an annotated `vX.Y.Z` tag using the same version. For example, for a new version `X.Y.Z`:

```sh
git push origin main
git tag -a vX.Y.Z -m "Release X.Y.Z"
git push origin vX.Y.Z
```

The [Build and release workflow](https://github.com/TLindenIII/robns-vector-macros/actions) packages the TOC-listed files and `tools/release-files.txt`, then runs the Lua 5.1 smoke tests against the extracted ZIP. A matching version tag publishes that validated ZIP to GitHub Releases and the CurseForge project identified in the TOC. CurseForge receives the same archive, current changelog and exact Forever game version from the TOC, with automatic publication upon moderator approval. Pushes to `main` build and test. A manual workflow run on `main` also verifies the CurseForge API connection.

The repository needs an Actions secret named `CF_API_TOKEN`. If an upload fails after a CurseForge attempt has been recorded, check the author dashboard before rerunning. The release includes `curseforge-upload.json` with the accepted CurseForge file ID when successful. If a pending `curseforge-attempt.json` exists with no receipt, confirm whether CurseForge received the file before removing the pending marker and retrying.

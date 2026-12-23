# Third-party notices

Robn's original Vector Macros code is released under the MIT License. The addon also uses the following data and development tools.

## English vocabulary

The bundled query index in `Data.lua` is generated in part from **Lists of the most frequently used (top) English words**, by GitHub user `david47k`, using the Google Books Ngram English dataset (release 20120701, books from 1950 to 2012).

- Source compilation: https://github.com/david47k/top-english-wordlists
- Source file: https://github.com/david47k/top-english-wordlists/blob/master/top_english_words_lower_10000.txt
- Source dataset: https://storage.googleapis.com/books/ngrams/books/datasetsv3.html
- License: Creative Commons Attribution 3.0 Unported (CC BY 3.0), https://creativecommons.org/licenses/by/3.0/
- Original source file SHA-256: `cc53293d5d64a60f5fe4bc6d7876c05bc9e52aace74a704a92204ce2520aab8d`

Vector Macros filters this source to English-letter terms, combines it with words from game texture names and original hand-written phrases, and generates numerical CLIP vectors for the resulting vocabulary. The vocabulary-derived data retains the attribution and license terms above. The source word list is included in `tools/english-words.txt` for reproducibility.

## Game icon identifiers and features

Thanks to the [WoW community listfile](https://github.com/wowdev/wow-listfile) contributors for their file-ID and filename reference. The bundled index retains the matching native icon IDs and texture names and associates them with visual features generated from a local installation of World of Warcraft: Forever 1.60.1 build 71542. The listfile project does not declare a redistribution license for its complete dataset. The MIT license for Robn's code does not grant rights to the underlying community dataset or Blizzard-owned material.

The game provides the original icon images when the addon displays them. The distributed feature index contains numerical search descriptors and filename/ID references, with no original or modified game image files. The game's characters, icon imagery and trademarks belong to Blizzard Entertainment.

## OpenAI CLIP

The development generator uses OpenAI CLIP ViT-B/32 (copyright 2021 OpenAI), whose source code is released under the [MIT License](https://github.com/openai/CLIP/blob/main/LICENSE). The model and full image tensors are local build inputs. The player download contains the generated numerical index and Lua search code.

## CASC reader

The development-only `tools/casc.py` comes from [hastecraft/forever-icons](https://github.com/hastecraft/forever-icons), copyright 2026 hastecraft, MIT License. Its copyright and permission notice are preserved in `tools/CASCREADER-LICENSE.txt`.

# Авторы и лицензии

Код, тексты, сюжет, неоновые вывески, афиши и сборка сцены сделаны для этой игры. Файлов, имён и текстов из Max Payne в ней нет.
Проверить, что у каждого файла в `assets/` есть источник: `node tests/credits.mjs`.

| Файлы | Что это | Источник и автор | Лицензия |
|---|---|---|---|
| `assets/characters/` | герой, бармен, враги | [Microsoft Rocketbox](https://github.com/microsoft/Microsoft-Rocketbox) | MIT, текст ниже |
| `assets/animations/gestures.glb` | жесты и ходьба в сюжетных сценах | [Microsoft Rocketbox](https://github.com/microsoft/Microsoft-Rocketbox) | MIT, текст ниже |
| `assets/animations/combat_clips.glb` | боевые анимации | [Mesh2Motion](https://github.com/Mesh2Motion/mesh2motion-app) и [Universal Animation Library](https://opengameart.org/content/universal-animation-library), Quaternius | CC0 |
| `assets/props/` | фасады, мебель, бар, пистолет, бита и остальные предметы | [Poly Haven](https://polyhaven.com) | CC0 |
| `assets/textures/` | асфальт, кирпич, дерево, металл, ночное небо | [Poly Haven](https://polyhaven.com) | CC0 |
| `assets/modules/` | детали уровня, собранные из предметов и текстур выше | `tools/build_level.gd` | CC0 |
| `assets/weapons/shotgun.glb` | дробовик Benelli M1, материалы свои | [OpenGameArt](https://opengameart.org) | CC0 |
| `assets/audio/music_bar.ogg` | «Coffee Black» | [GrimFrenzy](https://opengameart.org/content/coffee-black) | [CC-BY 3.0](https://creativecommons.org/licenses/by/3.0/) |
| `assets/audio/music_noir.ogg` | «Noire Crime Time» | [Alexandr Zhelanov](https://opengameart.org/content/noire-crime-time), https://soundcloud.com/alexandr-zhelanov | [CC-BY 3.0](https://creativecommons.org/licenses/by/3.0/) |
| `assets/audio/shot_`, `rack` | выстрелы | Free Firearm Sound Library, [OpenGameArt](https://opengameart.org) | CC0 |
| `assets/audio/rain.ogg`, `gutter.mp3` | дождь и водосток | amb-rain-loop-1, rain-gutter-loop, [OpenGameArt](https://opengameart.org) | CC0 |
| `assets/audio/` остальные | шаги, стекло, удары, двери, перезарядка, сердце | gun-reload-sound-effects, handgun-reload-sound-effect, shotgun-reload-sound-effects, glass-break, 10-clicks-and-switches, 75-cc0-breaking-falling-hit-sfx, 25-cc0-bang-firework-sfx, fantozzis-footsteps-grasssand-stone, 100-cc0-sfx, heartbeat-sounds, 37-hitspunches, [OpenGameArt](https://opengameart.org) | CC0 |
| `assets/fonts/Oswald.ttf` | основной шрифт | [The Oswald Project Authors](https://github.com/googlefonts/OswaldFont) | OFL 1.1, `Oswald-OFL.txt` |
| `assets/fonts/Pacifico.ttf` | рукописный шрифт | [The Pacifico Project Authors](https://github.com/googlefonts/Pacifico) | OFL 1.1, `Pacifico-OFL.txt` |
| `assets/rig/` | соответствие костей | `tools/write_imports.mjs` | своё |

Музыка и звуки обрезаны и выровнены по громкости. Движок: [Godot](https://godotengine.org), MIT.

## Microsoft Rocketbox

MIT License

Copyright (c) 2020 Microsoft

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

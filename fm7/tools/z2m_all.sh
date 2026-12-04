#!/bin/sh
# zsrc/ の Z80 のソースをまとめて src/x_*.asm に翻訳する
cd "$(dirname "$0")/.." && python tools/z2m.py src zsrc/defs.asm zsrc/vars.asm zsrc/ai.asm zsrc/world.asm zsrc/path.asm zsrc/tick.asm zsrc/stage.asm zsrc/events.asm zsrc/render.asm zsrc/records.asm zsrc/title.asm zsrc/screens.asm zsrc/data.asm zsrc/night.asm zsrc/game.asm zsrc/gen_art.asm zsrc/gen_icons.asm zsrc/gfxport.asm zsrc/inputport.asm zsrc/sound.asm zsrc/diskport.asm

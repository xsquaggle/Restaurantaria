#!/bin/bash
# Contact sheet of the storyboard stills, cropped to the right cabinet. Usage: sheet.sh <out.jpg>
FF=/z/ffmpeg/ffmpeg
F="fontfile=_font.ttf:fontsize=26:fontcolor=white:box=1:boxcolor=black@0.55:boxborderw=8:x=14:y=14"
C="crop=800:450:1100:380"
"$FF" -hide_banner -loglevel error -y -i 1_worn.png -i 2_gives.png -i 3_swings.png -i 4_swings_more.png -i 4b_hangs_on_one_screw.png -i 5_drops.png -i 6_board_gone.png -i 7_one_swipe.png -i 8_three_swipes.png -filter_complex "[0]$C,drawtext=$F:text='1 at rest'[a];[1]$C,drawtext=$F:text='2 grabbed - both screws hold'[b];[2]$C,drawtext=$F:text='3 first screw out - it swings on the other'[c];[3]$C,drawtext=$F:text='4 pulled further'[d];[4]$C,drawtext=$F:text='4b let go early - it hangs'[e];[5]$C,drawtext=$F:text='5 second screw out - it drops'[f];[6]$C,drawtext=$F:text='6 board gone'[g];[7]$C,drawtext=$F:text='7 one swipe'[h];[8]$C,drawtext=$F:text='8 three swipes'[i];[a][b][c][d][e][f][g][h][i]xstack=inputs=9:layout=0_0|800_0|1600_0|0_450|800_450|1600_450|0_900|800_900|1600_900,scale=1800:-1" -q:v 3 "$1" 2> _ff_err.txt
tail -c 300 _ff_err.txt

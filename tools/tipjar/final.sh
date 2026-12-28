cd /tmp/w/art
O=/tmp/w/art/f1; rm -rf $O; mkdir -p $O
python3 -I scene.py emblem 640 48 $O
python3 -I scene.py spin 384 32 $O 12
python3 -I scene.py coins,polish 1024 48 $O
python3 -I scene.py dirty 1024 40 $O
python3 -I scene.py front,back 1024 48 $O
echo done > $O/DONE

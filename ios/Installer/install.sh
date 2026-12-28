# Puts Containizer on this iPhone, without a computer. Runs in a-Shell mini:
#   curl -fsSL https://raw.githubusercontent.com/Developerelaman12/containizer-ios/main/ios/Installer/install.sh | sh
# The signing and the talk with the iPhone are done by siboot (github.com/FrizzleM/siboot). It comes from its author, always the
# same version, and containizer.py checks that it is this one before it runs.
# a-Shell: whether a command worked is seen by its file, not by its exit status; python3 comes last, when sh has read everything.
ours=https://raw.githubusercontent.com/Developerelaman12/containizer-ios/main/ios/Installer
siboot=FrizzleM/siboot
version=f4f925c12aa23f08b3f43c866876318b15b75154
ipa=
folder="$HOME/Documents/containizer"
mkdir -p "$folder"
rm -f "$folder/containizer.py" "$folder/page.html" "$folder/siboot.zip"
echo "Containizer: загружаю установщик… / loading the installer…"
curl -fsSL "$ours/containizer.py" -o "$folder/containizer.py"
curl -fsSL "$ours/page.html" -o "$folder/page.html"
curl -fsSL "https://raw.githubusercontent.com/$siboot/$version/ashell/bin/siboot.zip" -o "$folder/siboot.zip"
[ -f "$folder/siboot.zip" ] || curl -fsSL "https://cdn.jsdelivr.net/gh/$siboot@$version/ashell/bin/siboot.zip" -o "$folder/siboot.zip"
[ -f "$folder/containizer.py" ] || echo "Не загрузилось. Проверьте интернет и нажмите «Установить» ещё раз. / Not loaded. Check the internet and tap “Install” again."
[ -f "$folder/containizer.py" ] && python3 "$folder/containizer.py" $ipa

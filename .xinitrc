xrandr --auto
[[ -f ~/.screenlayout/default.sh ]] && .screenlayout/default.sh
[[ -f ~/.Xresources ]] && xrdb -merge -I$HOME ~/.Xresources
setxkbmap uscode
setxkbmap -option ctrl:nocaps
xmodmap ~/.xmodmap
xbindkeys
numlockx &
serve-code &
#barrier &
guake &
export XDG_CURRENT_DESKTOP=GNOME
systemctl --user import-environment DISPLAY XAUTHORITY XDG_CURRENT_DESKTOP
dbus-update-activation-environment --systemd DISPLAY XAUTHORITY XDG_CURRENT_DESKTOP
exec awesome

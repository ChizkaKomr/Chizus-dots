
hl.on("hyprland.start", function () 
  hl.exec_cmd("systemctl --user --no-block start graphical-session.target")
  hl.exec_cmd("hypridle")
  hl.exec_cmd("systemctl --user start hyprpolkitagent")
  hl.exec_cmd("quickshell & awww-daemon")
  hl.exec_cmd("wl-paste --type text --watch cliphist store &")
  hl.exec_cmd("wl-paste --type image --watch cliphist store &")
  hl.exec_cmd("xhost +SI:localuser:root")
end)







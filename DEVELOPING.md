# Development settings

Workday uses GSettings (dconf on elementary OS):

```sh
gsettings set com.github.jedihe.workday fragment-length 300       # 10–600 seconds
gsettings set com.github.jedihe.workday show-window-after 600     # 0 disables
```

Global shortcut commands (configure in System Settings):

```sh
/usr/bin/com.github.jedihe.workday --toggle-pause
/usr/bin/com.github.jedihe.workday --stop
```

; example configuration [fnl]

;system configuration
; NOTE example sys configuration

(init-system "dinit")

(install-packages
  ["alacritty" "ghostty"])

(format-disk {
  :device "/dev/vda"
  :table "gpt"
  :partitions [{
    :label "EFI"
    :fs "fat32"
    :size {:mib 1024}
  }]
})

(hostname "lostriver")
(timezone "Europe/Lisbon")
(locale "en_US.UTF-8")
(keymap "pt-latin1")

(user {:name "cavas"
       :shell "zsh"
       :groups ["wheel" "audio" "video"]})

; module declaration
; NOTE example module declaration

; system font | (font "ttf-jetbrains-mono-nerd"), this both downloads the font and sets it as main font
(font "Jetbrains")

; like stow, binding the dotfiles once the system is completely installed
(module :zsh
  { :plugins ["jq" "rg"]
    :shellCmd "nconfig" ; FIX only niri is supported
    :link { "niri" ".config/niri" }})

(module :neovim ; package name, only works if the package is already declared
 { :packages ["jq" "rg"]
    :shellCmd "vconfig" ; FIX only works for zsh for now
    :link { "nvim" ".config/nvim" }})

(module :niri
  { :packages ["nautilus"]
    :shellCmd "nconfig" ; FIX only niri is supported
    :link { "niri" ".config/niri" }})

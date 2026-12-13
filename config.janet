{:disk
 {:device "/dev/vda"
  :table :gpt

  :partitions [(vektor/part "EFI" :fat32 (vektor/mib 1024) :flags [:esp])
               (vektor/part "swap" :swap (vektor/gib 2))
               (vektor/part "root" :ext4 (vektor/gib 25))
               (vektor/part "home" :ext4 vektor/remaining)]
  :mounts [(vektor/mount "root" "/")
           (vektor/mount "EFI" "/boot/efi")
           (vektor/mount "home" "/home")]}

 :desktop
 {:desktopPortal [:gnome :wlr]
  :windowManager :niri
  :audio :pipewire}

 :system
 {:hostname "lostriver"
  :timezone "Europe/Lisbon"
  :locale "en_US.UTF-8"
  :keymap "pt-latin1"
  :users [(vektor/user "cavas" :shell :zsh)]}

 :hardware
 {:cpu :intel
  :gpu :virtual}

 :packages
 {:initSystem :dinit
  :base ["kitty" "lazygit"]}

 :repositories
 {:enable_arch [:extra :multilib]}

 :security
 {:priviledgeEscalation :doas
  :bootloader
  {:limine
   {:timeout 5
    :bootEntryName "MDE Box"
    :withWindows {:label "Gaming Machine"}
    :entries [(vektor/kernel "LostRiver (Dual Soul)" :standard)
              (vektor/kernel "Citadel (Fort Nick)" :hardened)]}}}}

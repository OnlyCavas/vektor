(defn mib [n] {:mib n})
(defn gib [n] {:gib n})

{
:disk
 {
   :device "/dev/vda"
   :table :gpt
   :partitions [
      {
        :label "EFI"  :fs :fat32 :size (mib 1024) :flags [:esp]
      }
      {
        :label "swap" :fs :swap  :size (gib 2)
      }
      {
        :label "root" :fs :ext4  :size (gib 25)
      }
      {
        :label "home" :fs :ext4  :size :remaining
      }
    ]
    :mounts [
      {
        :partition "root" :target "/"
      }
      {
        :partition "EFI"  :target "/boot"
      }
      {
        :partition "home" :target "/home"
      }
    ]
 }

 :desktop
 {
   :desktopPortal [:cosmic :wlr]
   :windowManager :niri
   :audio :pipewire
 }

 :system
 {
    :hostname "justabout"
    :timezone "Europe/Lisbon"
    :locale "en_US.UTF-8"
    :keymap "pt-latin1"
    :users [
      {
      :name "cavas" :shell :zsh :groups ["wheel" "audio" "video"]
      }
    ]
  }

 :hardware
 {
   :cpu :intel
   :gpu :virtual
 }

 :packages
 {
   :initSystem :dinit
   :base ["kitty"]
 }

 :repositories
 {
   :enable_arch [
     :extra :multilib
   ]
 }

 :security
 {
  :priviledgeEscalation :doas
  :bootloader
  {
    :limine
    {
      :timeout 5
      :bootEntryName "MDE Box"
      :withWindows {:label "Gaming Machine"}
      :entries [
        {
          :label "LostRiver (Dual Soul)" :package :standard
        }
        {
          :label "Citadel (Fort Nick)"   :package :hardened
        }
      ]
    }
  }
 }
}

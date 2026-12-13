# size
(defn vektor/mib "Size in MiB." [n] {:mib n})
(defn vektor/gib "Size in GiB." [n] {:gib n})
(def vektor/remaining :remaining)

# disk configuration
(defn vektor/part
  "Partition. size: (vektor/mib n) | (vektor/gib n) | vektor/remaining."
  [label fs size &named flags]
  (unless (index-of fs [:fat32 :ext4 :swap])
    (errorf "vektor/part %q: unknown fs %q" label fs))
  {:label label :fs fs :size size :flags flags})

(defn vektor/mount [partition target]
  {:partition partition :target target})

# user configuration
(defn vektor/user
  "User. Unset shell/groups use the Zig defaults."
  [name &named shell groups]
  {:name name :shell shell :groups groups})

(defn vektor/users [& names] (map vektor/user names))

# boot configuration
(defn vektor/kernel [label package]
  (unless (index-of package [:standard :lts :hardened])
    (errorf "vektor/kernel %q: unknown package %q" label package))
  {:label label :package package})

# firewall configuration
(defn vektor/allow [cluster &named protocol dport extend]
  {:clusterLabel cluster :protocol protocol :dport dport
   :extend extend :policy :accept})

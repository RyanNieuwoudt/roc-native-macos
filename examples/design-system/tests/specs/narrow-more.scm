; The second half of the design-system pages stay wide enough for both panes.
(test "narrow-more"
  (setup (local-storage "theme" "Sorbet"))
  (steps
    (press "cmd+5" :heard true)
    (window-size 900 600)
    (expect-visible (list "Categories"))
    (press "cmd+6" :heard true)
    (window-size 900 600)
    (expect-visible (list "Categories"))
    (press "cmd+7" :heard true)
    (window-size 900 600)
    (expect-visible (list "Categories"))
    (press "cmd+8" :heard true)
    (window-size 900 600)
    (expect-visible (list "Categories"))))

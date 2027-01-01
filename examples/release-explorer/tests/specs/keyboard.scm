; Load a project and read a different release using only the keyboard.
(test "keyboard"
  (steps
    (expect-tab-order (combo-box "Repository") (secure-field "GitHub token") (button "Load") (split "Releases and details"))
    (expect-accessibility (window _
                            (scroll-area
                              (static-text :value "Release Explorer")
                              (static-text :value "GitHub")
                              (static-text :value "Repository")
                              (combo-box "Repository" :value "roc-lang/roc" :focused #t)
                              (text-field "GitHub token")
                              (button "Load")
                              (static-text :value "Enter an owner and repository, then press Return.")
                              (split-group "Releases and details"
                                (scroll-area
                                  (static-text :value "Releases will appear here."))
                                (splitter :value 224)
                                (scroll-area
                                  (static-text :value "Choose a release to read its notes and see the available files."))))))
    (focus (combo-box "Repository"))
    (fill (combo-box "Repository") "tools/editor")
    (press "Enter")
    (expect-request 1 :method "GET" :url "https://api.github.com/repos/tools/editor/releases" :timeout 10000)
    (stub-http "page" :status 200 :body "[{\"id\":1,\"tag_name\":\"v2\",\"body\":\"New notes.\"},{\"id\":2,\"tag_name\":\"v1\",\"body\":\"Original notes.\"}]")
    (run-effect 1)
    (await-work)
    (expect-visible (text "tools/editor  ·  2 releases"))
    (expect-visible (text "New notes."))
    (expect-tab-order (combo-box "Repository") (secure-field "GitHub token") (button "Load") (split "Releases and details") (list "Releases"))
    (focus (list "Releases"))
    (press "ArrowDown" :heard false)
    (expect-visible (text "Original notes."))
    (expect-accessibility (window _
                            (scroll-area
                              (static-text :value "Release Explorer")
                              (static-text :value "GitHub")
                              (static-text :value "Repository")
                              (combo-box "Repository" :value "tools/editor")
                              (text-field "GitHub token")
                              (button "Load")
                              (static-text :value "tools/editor  ·  2 releases")
                              (split-group "Releases and details"
                                (scroll-area
                                  (table "Releases" :focused #t :rows 2
                                    (unknown :enabled #f
                                      (static-text :value "v2")
                                      (static-text :value "Undated"))
                                    (unknown :enabled #f
                                      (static-text :value "v1")
                                      (static-text :value "Undated"))))
                                (splitter :value 224)
                                (scroll-area
                                  (static-text :value "v1")
                                  (static-text :value "Stable")
                                  (static-text :value "Undated")
                                  (static-text :value "v1")
                                  (button "View on GitHub" :enabled #f)
                                  (static-text :value "Release notes")
                                  (static-text :value "Original notes.")
                                  (static-text :value "Files (0)")
                                  (static-text :value "No files attached."))))))))

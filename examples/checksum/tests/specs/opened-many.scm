; One request to open files takes one turn, however many files it has. files-sizes.scm
; judges how the work grows with them.
(test "opened-many"
  (setup (worker-pool 1) (hold-answers))
  (steps
    (open-files "tests/fixtures/Guide.txt" :times 512)
    (expect-work (roc-turn <= 2))
    (await-work)
    (expect-visible (text "512 wait for a digest"))))

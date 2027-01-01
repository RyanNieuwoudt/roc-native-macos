; The panel and button accept filtered files and folders in one choice.
(test "mixed"
  (steps
    (click (button "Choose Mixed…"))
    (files "tests/fixtures/outside.txt" "tests/fixtures/release")
    (await-work)
    (expect-visible (text "Got outside.txt, release/, 0 refused"))
    (click (file-button "Choose Mixed Button…"))
    (files "tests/fixtures/outside.txt" "tests/fixtures/release/sub" "tests/fixtures/none.txt")
    (await-work)
    (expect-visible (text "Got outside.txt, sub/, 1 refused"))
    (click (button "List"))
    (await-work)
    (expect-visible (text "deep: folder"))
    (click (button "Choose Mixed…"))
    (cancel-files)
    (await-work)
    (expect-visible (text "Canceled"))))

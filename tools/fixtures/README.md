# Why `fixtures.bin` is still here

It held the test positions for the encoder of the old Bonanza network, which
is gone. Nothing reads the file any more. The F-Droid recipe names it under
`scandelete`, and F-Droid's build fails when such a file is missing. Remove
that line from the recipe in fdroiddata first, then delete this folder.

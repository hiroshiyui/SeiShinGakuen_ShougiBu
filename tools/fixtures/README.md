# Why `fixtures.bin` is still here

It held the test positions for the encoder of the old Bonanza network, which
is gone. Nothing reads the file any more. Simply keep it: the F-Droid recipe
lists it under `scandelete`.

- With that line but without the file, F-Droid's build stops.
- With the file but without that line, F-Droid's scanner rejects it as an
  unknown binary.

F-Droid copies the newest build block for every new version. To remove the
file, delete it in a release whose build block in fdroiddata is written by
hand without the `scandelete` line.

# Bringing DataGhar's features into Saarank

The list was taken from DataGhar's code (github.com/subhn23/dataghar, v0.0.1).
DataGhar itself is not changed. Built in this order.

## 1. Search and views
- [x] Search all columns, or only chosen ones
- [x] Filter by ticking values, on several columns at once
- [x] Codes match whatever their spacing (`XX01AB0001` finds `XX01AB 0001`)
- [x] 50 rows a page, with the number of matches
- [x] Save a search as a named view; open and delete views

## 2. Import
- [x] Import every sheet of a workbook as one dataset 
- [x] Correct column types before importing, including code and yes/no
- [x] Key column: suggested for a unique code column, or chosen by hand
- [x] `.xls` and `.xlsm` files

## 3. Editing and updating
- [x] Edit a row; values are checked against the column type; key is fixed
- [x] History of every added row and changed cell, with old values
- [x] Update from a newer file: match rows by key, change cells, add rows and
      columns, keep rows missing from the file
- [x] Choose per cell when the file would overwrite an in-app edit
- [x] Summary of what an update did

## 4. Linked sheets
- [x] Show and search another sheet's columns, matched on the key

## 5. Dashboards
- [x] Several named dashboards per dataset: new, auto-generate, delete
- [x] Copy another dashboard's layout (configuration only, matched by name)
- [x] Bars split by a second column, with a numbers view
- [x] Filters accepting several values of a column
- [x] Move a chart earlier or later
- [x] Say how many rows had no number and were left out

Already in Saarank: count, sum and average; number tiles, bar, pie and table;
automatic overview on import; delete a dataset.

## 6. Encrypted storage
- [x] Database encrypted with a random key held by the system (Android
  keystore, macOS keychain, Windows credential protection, Linux keyring)

## 7. Send to another device
- [ ] Find nearby devices on the same Wi-Fi and accept on the other screen
- [ ] Connect by QR code and 4-digit PIN, or a typed code
- [ ] Send with data, or setup only (no cell values)
- [ ] Receiver accepts; may replace or keep an existing copy

This part needs Android's network permission, and camera permission for QR. From
then on "the app cannot use the network" is no longer true: it will be "the app
never connects through the internet". Built last, so everything before it keeps
the stronger promise.

## Platforms
Saarank builds for Android, macOS, Linux and Windows. The web is left to DataGhar:
its database and file reading would need rewriting, and data there is not encrypted.

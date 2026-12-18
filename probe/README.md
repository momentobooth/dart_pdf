# Paper probe

A small test app for the paper size support of the `printing` package: listing the papers of a printer, printing on one of them, matching a page format to a paper, and the paper the print dialog starts with. It uses the `printing` package of this repository through a path dependency (`../printing`), so it tests whatever the current branch contains.

It is not part of the package. Merge or cherry-pick the branch `tools/paper-probe` into a working branch to use it, and leave it out of pull requests to DavBfr/dart_pdf.

## Running

```sh
cd probe
flutter run -d windows   # or -d linux, -d macos
```

Keep the path of the checkout short on Windows; MSBuild fails on long paths.

## What it does

- **Printer and papers**: pick a printer at the top left; the list shows the papers from `Printing.listPaperSizes` with their id and size in mm. On a platform without `listPaperSizes`, the log shows the error.
- **Print test page with paper:** prints on the selected paper with `directPrintPdf(paper:)`.
- **Print test page via format match**: prints with the size of the selected paper as `format`, without `paper`, so the plugin has to find the paper itself.
- **Standard format**: with a standard format (A4, A5, A6, Letter, 4x6 in, 2x6 in), opens the print dialog (`layoutPdf`), or prints directly on the selected printer without `paper`, which works without a paper list. The dialog can also be opened with the exact size of the selected paper. On Windows, "Modern dialog" switches to the modern dialog.
- **Error cases**: a paper id the printer does not have, `paper:` on a printer that does not exist, and format matching on a printer that does not exist. Each should log one error and never a line starting with `UNHANDLED`.

The test page has a frame on the edge of the page and a ruler from the middle of every edge, in mm, to read how much the printer cuts off on each side. It also states the paper, the printer, the mode, and the page size and margins the plugin passed to `onLayout`.

The log lists for every print the page size and margins `onLayout` got, which shows the paper that was used, also when printing to a PDF printer.

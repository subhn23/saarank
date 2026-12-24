# Saarank (सारांक): project plan

*Saarank* joins सार (essence) and अंक (number).

An open-source Android app that turns CSV and Excel files into dashboards, fully offline, with questions in English, Hindi and mixed Hindi-English.

## 1. Goals and limits

**Goals**
- Works with no network. The release build has no `INTERNET` permission.
- Runs on a 3 GB, Android 10 phone.
- A first-time user gets a dashboard from a file without typing anything.
- AI is optional. Every feature except free phrasing works without a model.

**Not in the first release**
Live data connectors, collaboration, free-form report canvas, "why" questions, voice input, iOS, Odia, model fine-tuning.

## 2. Test devices

| | Nokia 6.1 (minimum) | Second phone (AI testing) |
|---|---|---|
| Android | 10 (API 29) | 14 (API 34), custom build |
| CPU | 8 x Cortex-A53 | 2 x A75 + 6 x A55, has dot product |
| RAM | 2.7 GB | 3.7 GB |
| Screen | 1080x1920 | 720x1600 |
| Play services | Present | Not found, so nothing may depend on them |

## 3. Stack

| Need | Choice | Note |
|---|---|---|
| UI | Flutter, `minSdk 29` | |
| Storage and queries | SQLite (`sqlite3` / `drift`) | Revisit DuckDB only if benchmarks fail |
| Charts | `fl_chart` | |
| CSV / Excel | `csv`, `excel` | Verify memory use on large `.xlsx` early |
| PDF | `pdf` | Hindi text shaping must be verified early; fallback is to embed rendered images |
| AI (later) | llama.cpp or LiteRT-LM behind an interface | Decided by benchmark |

Check each package's licence and maintenance state before adding it.

## 4. Architecture

```
File -> Importer -> Profiler -> SQLite
                                  |
Question -> Interpreter -> ChartSpec -> Validator -> Query builder -> Chart + summary
Tap UI  ------------------^                                             |
                                                                   Export (PDF, PNG)
```

`ChartSpec` is the one contract. Tap editing, rules and any future model all produce it, and only the query builder writes SQL.

```json
{
  "version": 1,
  "chart": "bar",
  "measures": [{"column": "sales_amt", "agg": "sum"}],
  "dimensions": [{"column": "region"}],
  "filters": [{"column": "order_date", "op": "relative", "value": "last_month"}],
  "sort": {"by": "measure", "dir": "desc"},
  "limit": 10
}
```

```
lib/
  core/spec/         ChartSpec, validation
  data/import/       CSV, Excel
  data/profile/      column types and roles
  data/query/        ChartSpec -> parameterised SQL
  interpret/         Interpreter interface, rules/, model/ (later)
  dashboard/         tiles, layout, filters
  summary/           templates (en, hi)
  export/            PDF, PNG
```

## 5. Question understanding (rules)

1. Normalise: case, Devanagari digits, Indian number words (lakh, crore), spelling variants.
2. Find intent words: total/kul/कुल, average/ausat/औसत, top/sabse zyada/सबसे ज़्यादा, trend.
3. Find time phrases: last month/pichle mahine/पिछले महीने, this year/is saal.
4. Match columns: exact name, then user-defined synonyms, then fuzzy match.
5. Build a ChartSpec. If anything is ambiguous, show choices instead of guessing.
6. Always show the interpretation as editable chips.

Word lists live in plain data files so contributors can add phrases without writing code. "kal" (yesterday or tomorrow) resolves to yesterday for past data and is shown in the chips.

## 6. Milestones

Each one ends with a runnable app, checked on both phones.

| # | Deliverable | Done when |
|---|---|---|
| 0 | Repo, licence, CI, empty app | Builds and installs on both phones; release manifest has no `INTERNET` |
| 1 | CSV import and profiler | 100k-row file imports without crashing; column types are correct on sample files and editable |
| 2 | ChartSpec, query builder, 5 chart types | Unit tests compare query results with hand-computed values |
| 3 | Starter dashboard and tap editing | A sample file gives a useful dashboard with no typing |
| 4 | Excel import | Sample `.xlsx` files import; unsupported features give a clear message |
| 5 | English, Hindi, mixed questions | At least 85% correct on a held-out question set; wrong-but-confident answers under 5% |
| 6 | Summaries, trends, outliers, PDF/PNG export | Figures match query results; Hindi renders correctly in PDF |
| 7 | Release 0.1 | Signed APK on GitHub Releases, docs, sample data |
| 8 | AI experiment (second phone) | 270M model measured for load time, seconds per question, peak memory and accuracy against rules |

**Milestone 8 rule:** ship AI assist only if it answers a useful share of the questions the rules miss, within about 5 seconds, without the app being killed for memory. Fine-tuning stays deferred.

## 7. Performance targets (Nokia 6.1, to be confirmed by measurement)

| Measure | Target |
|---|---|
| Cold start | under 3 s |
| Import 100k rows x 15 columns | under 60 s, with progress and cancel |
| One chart query | under 1 s |
| APK size | under 50 MB |

Import and queries run off the UI thread and stream rows.

## 8. Testing
- Unit tests: profiler, query builder, interpreter.
- Question set: 200+ per language style, written by people who did not write the rules; part held out.
- Files: messy headers, mixed date formats, Indian digit grouping (1,23,456), blank cells, Hindi column names.
- Device check at each milestone, including airplane mode.

## 9. Open source

- **Licence:** Apache-2.0 (permissive, with a patent grant).
- **Files:** README (English and Hindi), CONTRIBUTING, CODE_OF_CONDUCT, SECURITY, issue templates.
- **Data:** synthetic samples only. No real business or patient records in the repo, tests or issues.
- **Models:** not committed to the repo. Gemma and FunctionGemma use Google's own terms, so prefer an Apache-2.0 model if one performs well enough; otherwise the user imports the file and accepts its terms.
- **Distribution:** GitHub Releases first, F-Droid later (it restricts non-free components).

## 10. Risks

| Risk | Response |
|---|---|
| Low memory on the Nokia | Stream imports, aggregate in SQL, cap chart points |
| Large Excel files exhaust memory | Set a size limit, suggest CSV |
| Hindi rendering in PDF | Prototype in milestone 0 or 1 |
| Rules miss natural phrasing | Editable chips and suggestions; collect phrases from testers by manual export |
| Model too slow | The app is complete without it |

## Open items
- Check the name on GitHub, Play Store, F-Droid and the trademark register before publishing.
- Confirm the licence and GitHub account or organisation.
- Confirm you have the right to publish this if it uses employer time or equipment.

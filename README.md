# Food Log

A mobile-first daily food tracker built with React, Vite, and TypeScript for GitHub Pages.

The default day is optimised for a routine of morning supplements, Man Shake + WPI breakfast, Paul's lunch shake, Man Shake + WPI evening meal, optional snacks, and daily notes.

Known default nutrition context:

- Man Shake serving: 56 g.
- Per Man Shake serving: 203 Cal, 29.4 g protein, 2.5 g fat, 9.9 g carbohydrate, 6.9 g dietary fibre, 160 mg sodium, and 400 mg calcium.
- WPI protein serving with the Man Shake: 2 scoops = 30 g.
- Per WPI serving: 124 Cal, 24 g protein, 1.8 g fat, 1.8 g carbohydrate, 0 g fibre, 93 mg sodium, and 123 mg calcium.
- Default Man Shake + WPI meal: 327 Cal before any added milk, fruit, or other extras.
- Paul's lunch shake recipe: 1 cup spinach or kale, 1/2 avocado, 1/2 cup frozen mixed berries, 1/4 cup oats, 2 tbsp ground flaxseeds or walnuts, 1 scoop protein powder, 1 cup soy milk, 1/2 tsp cinnamon, 1 tsp cacao nibs, and optional 1 tsp plant sterol powder.
- Default Paul's lunch shake: 600 Cal.
- Default water intake: coffee 400 ml, bottle of water 700 ml, AgeMate 240 ml, and glass of water 400 ml. Amount fields are free text, and dashboard totals use the first number found in each consumed entry.

## Public Data

This repository is intentionally public for the personal fitness workflow, so committed `/data` and `/photos` files are public too.

This app does not include analytics, CDN scripts, or a backend. It does not bundle a GitHub token and does not contain any hardcoded token.

## Run Locally

```bash
npm install
npm run dev
```

Vite prints the local URL, usually `http://localhost:5173/`.

## Build Locally

```bash
npm run build
```

The static site is generated in `dist/`. The build output should not include repository `/data` or `/photos` folders for v1.

## Deploy to GitHub Pages

This repository includes `.github/workflows/deploy.yml`.

1. In GitHub, open repository **Settings**.
2. Go to **Pages**.
3. Set **Build and deployment** source to **GitHub Actions**.
4. Push to `main` or run the workflow manually.

The workflow runs `npm ci`, `npm run build`, uploads `dist`, and deploys using the official GitHub Pages actions.

## Vite Base Path

`vite.config.ts` infers the repository name from `GITHUB_REPOSITORY` during GitHub Actions builds. For local builds it falls back to `/FoodApp/`, matching the current repository URL shape:

```text
https://OWNER.github.io/FoodApp/
```

If this app is moved to a different repository, update the local fallback and manifest paths as needed.

## GitHub Saving

The app is fixed to save into this repository so another Codex session can read daily JSON and photos at any time.

Saving uses the GitHub REST API from the browser. On the first save on a device, the app asks for your fine-grained personal access token, stores it in that browser's local storage, and then writes to `PaulNichols/FoodApp` on `main`.

Token rules:

- No token is hardcoded in the app, workflow, source, README examples, or environment files.
- The token is stored only in the browser on that device, not in the repository.
- The token is never logged.
- Use **Forget token** in the app if you want that browser to remove the saved token.

Create a fine-grained GitHub token scoped to this single repository only with minimum **Contents: Read and write** permission. Do not grant broad account or organization permissions.

When saving, the app commits:

- `data/yyyy/mm/yyyy-mm-dd.json`
- `photos/yyyy/mm/yyyy-mm-dd/*.webp`

Existing files are updated by fetching the current file SHA first.
When a session token is available, opening a date loads the saved GitHub JSON back into the form so you can edit and save that day again.
Each save also removes repository `/data` and `/photos` files with path dates more than one month older than the current Brisbane date.
The scheduled analysis workflow applies the same one-month retention, so old dated JSON and photo files are cleaned even if you do not save from the phone that day.

Another Codex session can analyse the saved repository files directly from `/data` and `/photos`; there is no manual export step in the app.

## Daily JSON

One JSON file is stored per day:

```text
data/yyyy/mm/yyyy-mm-dd.json
```

The JSON includes supplements, default meals, replacement meal notes/photos, snacks, serving details, water intake, daily notes, and Brisbane timestamps.

For more accurate calorie estimates, replacement meals and snacks can include `servingDescription`, such as:

- `banana 120g`
- `Greek yoghurt 200g`
- `chicken 180g, rice 1 cup, vegetables 2 cups`

Photos help identify food, but serving sizes drive calorie accuracy.

Water intake is stored as `waterIntake.entries`, with each entry containing:

- `id`
- `label`
- `amountMl`
- `consumed`

Meal and snack entries may also include editable analysis fields:

- `analysis.itemName`
- `analysis.calories`
- `analysis.nutrition.proteinGrams`
- `analysis.nutrition.carbohydrateGrams`
- `analysis.nutrition.fatGrams`
- `analysis.nutrition.sugarGrams`
- `analysis.nutrition.fibreGrams`
- `analysis.confidence`
- `analysis.source`
- `analysis.notes`

If you edit the analysis fields in the app, the entry is marked as `source: "manual"` so the scheduled analyser will not overwrite it. Automated estimates may use `source: "codex"` or `source: "openai"` depending on which analyser created them.

## Codex Food Summary

The automation-readable summary is generated at:

```text
data/codex-food-summary.json
```

It contains the latest 31-day window by default, including logged/missing days, supplement completion, default meal adherence, replaced meals, snack count, photo count, water intake, estimated calories and nutrition macros when available, and per-day meal/snack analysis metadata.

The summary deliberately avoids copying raw daily notes or supplement notes. Those remain in the dated JSON files when deeper manual review is needed.

Run it locally with:

```bash
npm run summarise:food
```

Optional environment variables:

- `FOOD_SUMMARY_DAYS` controls the window length.
- `FOOD_SUMMARY_END_DATE` sets the end date as `yyyy-mm-dd` for repeatable checks.

## Food Data Retention

FoodApp keeps one Brisbane calendar month of dated repository data.

Retention removes old files that match:

- `data/yyyy/mm/yyyy-mm-dd.json`
- `photos/yyyy/mm/yyyy-mm-dd/*`

It does not remove `data/codex-food-summary.json`.

Run the same cleanup locally with:

```bash
npm run cleanup:food
```

Optional environment variable:

- `FOOD_RETENTION_END_DATE` sets the end date as `yyyy-mm-dd` for repeatable checks.

## Scheduled Food Analysis

GitHub Actions runs [Analyse food logs](../../actions/workflows/analyse-food.yml) daily at 8:30 pm Brisbane time. It checks the last 31 calendar days for new or changed entries, preserves manual estimates, applies one-month retention and rebuilds `data/codex-food-summary.json`. Only updated data and photos are committed. Keep the local Codex schedule paused while GitHub handles this job.

Meal descriptions, notes and photos are sent to Azure OpenAI with response storage disabled. The workflow uses GitHub OIDC on `main` with a dedicated managed identity. The only granted operation is creating responses on the model account. The workflow needs no permanent API key. To provision the identity and repository settings, use `scripts/configureFoodIdentity.ps1` with the intended subscription, resource group, account and deployment.

Run the workflow manually on `main` to test the model with temporary sample data before processing real logs. A failed analysis prevents publication. Correct missing photos or configuration errors and run again. The next successful run also catches up on outstanding entries within the 31-day window.

## Weekly Codex Analysis

A later Codex job can read repository files directly from:

- `/data/codex-food-summary.json`
- `/data`
- `/photos`

Useful weekly analysis targets:

- default meal consistency
- supplement consistency
- creatine consistency
- AgeMate consistency
- collagen peptides consistency
- evening meal replacements
- snack frequency
- photos of replacement meals
- whether under-eating after swimming or training appears likely
- whether dinners or snacks are the main issue
- simple improvements for the next week

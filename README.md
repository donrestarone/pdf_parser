# PDF Metrics Parser

Extracts structured financial and operational metrics from a folder of PDF reporting packages. Outputs JSON and CSV for review and analysis.

## Requirements

- **Ruby 3.0+** (tested on 3.4+)
- **pdf-reader** gem

## Setup

```bash
gem install pdf-reader
```

## Usage

Place PDF files in a directory (default: `pdfs/`), then run:

```bash
ruby lib/pdf_parser.rb
```

To specify a different directory:

```bash
ruby lib/pdf_parser.rb path/to/pdfs
```

## Output

| File | Format | Description |
|---|---|---|
| `output/all_metrics.json` | JSON | Full structured data — companies → periods → metrics |
| `output/metrics_summary.csv` | CSV | Flat table (company × period rows, metric columns) |
| `output/by_company/*.csv` | CSV | One file per company with period-level time series |

### JSON Structure

```json
{
  "companies": {
    "LendBridge": {
      "periods": {
        "Q2 2025": {
          "Revenue": "12.7M",
          "Gross Margin": "62%",
          "Loan Book": "$316M",
          ...
        }
      }
    }
  },
  "portfolio_snapshots": [...],
  "errors": [...]
}
```

### CSV Structure

Each row is a company + period. Columns span every metric found across all PDFs.

## What It Extracts

- **Revenue & ARR** — recognized revenue, quarterly revenue, gross transaction revenue, contracted/subscription ARR
- **Margins** — gross margin, net interest margin, pre-provision margin
- **Retention** — net dollar retention, logo churn, gross revenue retention
- **Operations** — headcount, cash, monthly net burn, contribution margin
- **Company-specific** — loan book, shipments, TPV, take rates, paying entities, pipeline, sector mix
- **Commentary** — extracted alongside metrics for context

Metric names are normalized across company-specific conventions (e.g. "Net Dollar Retention", "Net Revenue Retention", "NRR" all map to `NDR`).

## Supported PDFs

The parser handles **10 companies** across Q2 2024 – Q2 2025:

- Apex Freight / FleetLink (freight marketplace)
- LendBridge (specialty finance)
- NovaCloud, MediSight, TalentVault, CarbonTrack, ConstructIQ, PeopleFlow (SaaS)
- ClearPay (payments)
- Portfolio Snapshot (multi-company summary)

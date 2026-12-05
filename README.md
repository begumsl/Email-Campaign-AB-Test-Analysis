# E-Mail Campaign A/B Test Analysis

Statistical evaluation of a three-arm e-mail experiment (64,000 customers)
to determine whether e-mail campaigns increase conversion, website visits,
and spend, and which campaign performs best.
Analysis in SQL Server 2025; p-values computed in R.

## Key Findings

| Metric | Mens E-Mail | Womens E-Mail | No E-Mail |
|---|---|---|---|
| Conversion (primary) | 1.25% | 0.88% | 0.57% |
| Visit | 18.28% | 15.14% | 10.62% |
| Spend per customer | $1.42 | $1.08 | $0.65 |

Pairwise comparisons: conversion
| Comparison | z | p (Holm) | Difference (pp) | 95% simultaneous CI | Lift | Odds ratio | Magnitude |
|---|---:|---:|---:|:---:|---:|---:|---|
| Mens – No E-Mail | 7.39 | 4.57e-13 | 0.68 | [0.46, 0.90] | 118.84% | 2.20 | Small |
| Womens – No E-Mail | 3.78 | 3.14e-04 | 0.31 | [0.11, 0.51] | 54.33% | 1.55 | Very small |
| Mens – Womens | 3.71 | 3.14e-04 | 0.37 | [0.13, 0.61] | 41.80% | 1.42 | Very small |

- Both campaigns outperformed the control group on all three metrics.
- Mens E-Mail roughly doubled the conversion rate compared with no e-mail
  (+0.68 pp; 95% simultaneous CI: 0.46 to 0.90 pp), about 7 additional
  conversions per 1,000 customers.
- Mens E-Mail ranked first on every metric; its spend advantage over
  Womens E-Mail is borderline (CI includes zero).
- Standardized effect sizes were small, but relative lifts were large
  enough to be meaningful from a business perspective.

## Business Question

Does an e-mail campaign increase conversion, visits, and spend compared
with customers who received no e-mail? If so, which campaign, men's or
women's merchandise, is more effective?

## Dataset

- Source: [Kevin Hillstrom, MineThatData E-Mail Analytics and Data Mining
  Challenge (2008) ](https://blog.minethatdata.com/2008/03/minethatdata-e-mail-analytics-and-data.html)
- 64,000 customers who purchased within the previous 12 months
- Randomly assigned to three groups; outcomes tracked for two weeks
- Primary metric: conversion. Secondary: visit, spend. α = 0.05

## Approach

1. Data quality: checked NULLs, inconsistencies, ranges, and duplicate rows
2. Experiment validity: sample ratio mismatch test (χ², p = 0.904) and
   covariate balance with standardized mean differences (max |SMD| = 0.017)
3. Omnibus tests: chi-square for conversion and visit, one-way ANOVA for spend
4. Pairwise tests: two-proportion z-test and Welch's t-test with Holm
   correction; Bonferroni simultaneous confidence intervals
5. Effect sizes: odds ratio (conversion), Cohen's h (visit), Cohen's d (spend),
   interpreted together with lift and per-1,000-customer impact

## Tools

- SQL Server 2025: data cleaning, validity checks, test statistics
- R: p-values (SQL Server has no chi-square, F, t, or normal distribution functions)

## Repository Structure

| File | Description |
|---|---|
| `abtestdataquality.sql` | Data cleaning |
| `abtest.sql` | Validity checks and analysis |
| `abtest.R` | p-value calculations |
| `abtest-report.pdf` | Full report |

## Limitations

- Data are from 2008, with a two-week follow-up only.
- Profitability could not be assessed (no cost or margin data).
- No customer ID; 6,562 identical rows were assumed to be distinct customers.

## Full Report

See [abtest-report.pdf](abtest-report.pdf) for hypotheses, assumption
checks, all pairwise results, and discussion.

/*			A/B TEST E-MAIL ANALYSIS

Does the e-mail campaign increase the conversion rate, site visits, and spend compared with customers who did not receive an e-mail?
If so, which is more effective: the women's e-mail or the men's e-mail?

# Dataset
Source: Kevin Hillstrom, MineThatData E-Mail Analytics and Data Mining Challenge (2008).
64,000 customers; customers who had made a purchase within the last 12 months were randomly assigned to three groups, and
outcomes were tracked for 2 weeks following the e-mail

# Data Preparation and Experiment Validity
Data quality and experiment validity checks were performed prior to the analysis in the abtestdataquality.sql file.
No SRM was detected, and the groups were observed to be balanced in terms of pre-assignment characteristics.
According to the dataset description, customers were randomly assigned to the groups. Assuming that each row represents a separate customer and that each customer
appears in only one group, the observations were treated as independent. This assumption applies to all of the tests below.

# Groups
Womens E-Mail : 21,387 customers
Mens E-Mail   : 21,307 customers
No E-Mail     : 21,306 customers (control group)

# Metrics
Primary metric : Conversion (conversion rate)
Secondary      : Visit (visit rate), Spend (spend per customer,
                 including customers with zero spend)

# Statistical Framework
Significance level: α = 0.05
Conversion, Visit : Chi-square test, followed by pairwise z-tests + Holm correction
Spend             : Assumption checks, one-way ANOVA, followed by
                    Welch t-tests + Holm correction
Effect size       : Confidence intervals (Bonferroni), Lift, Odds Ratio (Conversion;
                    source: Chen et al. (2010)), Cohen's h (Visit), Cohen's d (Spend)
					Significance decisions are based on Holm-adjusted p-values. Bonferroni confidence intervals are used to show the magnitude and uncertainty of the differences.
Tools             : SQL Server 2025 (calculations), R (p-values; since SQL Server
                    does not provide chi-square, F, t, or normal distribution functions)
*/


-----1) Primary Metric: Conversion Rate

/*
    H0: The conversion rate is the same across segments.
    HA: At least one segment has a different conversion rate.

	Since the proportions of three groups are compared, a chi-square test is used.
	For the chi-square test to be applied, the conditions of independence and sufficient expected frequencies must be met.
	  1. Independence: Since customers were randomly assigned to the groups and each customer appears in only one group, the observations are assumed to be independent.
	  2. Sufficient expected frequency: The expected count in each cell must be at least 5. This is checked in the view below; the smallest expected count is 192.41, so the condition is met.
*/

-- Expected and observed counts are listed for applying the chi-square test.
go
create or alter view vw_segment_conversion_summary as
with segment_counts 
as(
select segment,
	   count(case when conversion=1 then 1 end ) as converted_count,
	   count(case when conversion=0 then 1 end ) as non_converted_count,
	   count(conversion) as total_count
from abtesting
group by segment
), pooled_rates as
(
select *,
	   (sum(converted_count)over())*1.0 / (sum(total_count) over())  as pooled_converted_rate,
	   (sum(non_converted_count) over())*1.0 /( sum(total_count) over() ) as pooled_non_converted_rate
from segment_counts
)
select *,
	  converted_count*1.0/total_count as converted_rate,
	  total_count*pooled_converted_rate as expected_converted_count,
	  total_count*pooled_non_converted_rate as expected_non_converted_count
from pooled_rates
go

-- The chi-square test is applied.
with chi_square_parts as
(
select * ,
		square(converted_count - expected_converted_count)/expected_converted_count as chi_converted,
		square(non_converted_count-expected_non_converted_count)/ expected_non_converted_count as chi_non_converted
from vw_segment_conversion_summary
) 
select sum(chi_converted) + sum(chi_non_converted) as chi_square_stat
from chi_square_parts;

/*
	Chi-square statistic = 55.258
	Degrees of freedom (df) = (3-1)*(2-1) = 2
	p-value = 1.002e-12  (calculated in R: abtest.R › 1.1 Conversion – Chi-square test)

	Since the p-value is smaller than the significance level of 0.05, H0 is rejected.
	Accordingly, at least one segment's conversion rate differs from the others.
*/

--To identify which segments the difference lies between, pairwise z-tests are applied and the p-values are adjusted with the Holm method.
go
create or alter view vw_segment_pairs as
select * from ( values (1,'Mens E-Mail','No E-Mail'),
					   (2,'Womens E-Mail','No E-Mail'),
					   (3,'Mens E-Mail','Womens E-Mail') ) as t(pair_order,segment_a,segment_b)
go

with segment_pairs as
(
select p.pair_order,
	   a.segment as segment_a,
	   b.segment as segment_b,
	   a.converted_count as x1,
	   b.converted_count as x2,
	   a.total_count as n1,
	   b.total_count as n2,
	   a.converted_rate as converted_rate_a,
	   b.converted_rate as converted_rate_b
from vw_segment_pairs p
join vw_segment_conversion_summary a on a.segment = p.segment_a
join vw_segment_conversion_summary b on b.segment = p.segment_b
),
pooled_rates as
(
select *,
     (x1+x2)*1.0/(n1+n2) as pooled_rate
from segment_pairs
), standard_errors as
(
select *,
	sqrt(  (pooled_rate*(1-pooled_rate))/n1 + (pooled_rate*(1-pooled_rate))/n2 ) as standard_error
from pooled_rates
)
select segment_a,
	   segment_b,
	   (converted_rate_a-converted_rate_b) /standard_error as z_score
from standard_errors
order by pair_order asc;

/*
	Since the chi-square test showed that at least one segment differs, pairwise z-tests were used to examine between which pairs the difference lies.
	z-scores were calculated in SQL Server using the pooled standard error; two-sided p-values were calculated in R and adjusted with the Holm method
	(abtest.R › 1.2 Conversion – Pairwise z-tests (Holm)).

	Comparison                     z       p (Holm)    Result
	Mens E-Mail - No E-Mail        7.39    4.57e-13    Mens E-Mail higher
	Womens E-Mail - No E-Mail      3.78    3.14e-04    Womens E-Mail higher
	Mens E-Mail - Womens E-Mail    3.71    3.14e-04    Mens E-Mail higher

	Since all three adjusted p-values are smaller than 0.05, the differences in conversion rate
	between all segment pairs are statistically significant. Since all three z-scores are positive,
	the segments are ranked by conversion rate as Mens E-Mail > Womens E-Mail > No E-Mail.

	On the primary metric, both e-mails are more effective than the control group;
	Mens E-Mail shows a higher conversion rate than Womens E-Mail.
*/

--The magnitude of the differences is examined with confidence intervals, lift, and the odds ratio.
--Since Holm has no direct confidence interval counterpart, Bonferroni was used for the intervals.
--For three comparisons and two-sided intervals, α = 0.05 / 3 / 2 → z* = 2.394 (in R: qnorm(1 - 0.05/6)).
with pair_rates as
(
select p.pair_order,
	   p.segment_a,
	   p.segment_b,
	   a.converted_rate as converted_rate_a,
	   b.converted_rate as converted_rate_b,
	   a.total_count as n_a,
	   b.total_count as n_b,
	   a.converted_rate - b.converted_rate as rate_diff
from vw_segment_pairs p 
join vw_segment_conversion_summary a on p.segment_a = a.segment
join vw_segment_conversion_summary b on p.segment_b = b.segment
), standard_error as
(
select segment_a,
	   segment_b,
	   rate_diff,
	   pair_order,
	   converted_rate_a,
	   converted_rate_b,
	   sqrt(converted_rate_a*(1-converted_rate_a)/n_a + converted_rate_b*(1-converted_rate_b)/n_b) as SE
from pair_rates
),confidence_intervals as
(
select segment_a,
	   segment_b,
	   rate_diff,
	   pair_order,
	   converted_rate_a/(1-converted_rate_a) as odd_a,
	   converted_rate_b/(1-converted_rate_b) as odd_b,
	   rate_diff/ converted_rate_b as lift,
	   rate_diff - SE*2.394 as lower_bound,
	   rate_diff + SE*2.394 as upper_bound
from standard_error
)	
select segment_a,
	   segment_b,
	   cast( rate_diff*100 as decimal(10,2)) as rate_diff_pp,
	   cast(lower_bound*100 as decimal(10,2))as lower_bound_pp,
	   cast(upper_bound*100 as decimal(10,2)) as upper_bound_pp,
	   cast( lift*100 as decimal(10,2)) as lift_pct,
	   cast(odd_a/odd_b as decimal(10,2))as odds_ratio
from confidence_intervals
order by pair_order asc;

/*
	With the Bonferroni adjustment, the 95% confidence level applies to all three intervals simultaneously
	containing the true differences. Effect sizes were classified using the odds ratio thresholds of Chen et al. (2010).
	Since the conversion rate of the control group (baseline rate) is approximately 0.57%, the thresholds for low baseline rates
	(1.68 / 3.47 / 6.71) were used. When the baseline rate is low, the odds ratio is close to the risk ratio,
	so it can also be interpreted as a "times" (multiplicative) factor.

	Mens E-Mail - No E-Mail:
	The conversion rate of the Mens E-Mail group is 0.68 percentage points higher than that of the control group. We can say
	with 95% confidence that the true difference lies between 0.46 and 0.90 percentage points. In relative terms, the conversion rate
	is 118.84% higher, i.e., approximately 2.2 times as high. With OR = 2.20, the effect is classified as small.
	This difference corresponds to approximately 7 additional conversions per 1,000 customers, or approximately 4-5 based on the lower bound of the confidence interval.

	Womens E-Mail - No E-Mail:
	The conversion rate of the Womens E-Mail group is 0.31 percentage points higher than that of the control group. We can say
	with 95% confidence that the true difference lies between 0.11 and 0.51 percentage points. In relative terms, the conversion rate
	is 54.33% higher, i.e., approximately 1.5 times as high. With OR = 1.55, the effect is very small, although it is close
	to the small threshold. This difference corresponds to approximately 3 additional conversions per 1,000 customers, or approximately 1
	based on the lower bound of the confidence interval. The lower bound being close to 0 indicates that the true effect may be small.

	Mens E-Mail - Womens E-Mail:
	The conversion rate of the Mens E-Mail group is 0.37 percentage points higher than that of the Womens E-Mail group. We can say
	with 95% confidence that the true difference lies between 0.13 and 0.61 percentage points. In relative terms, the conversion rate
	is 41.80% higher, i.e., approximately 1.4 times as high. With OR = 1.42, the effect is very small. This difference corresponds to
	approximately 4 additional conversions per 1,000 customers, or approximately 1 based on the lower bound of the confidence interval.

	Overall conclusion:
	Both e-mails increase the conversion rate compared with the control group. According to the odds ratio thresholds,
	the effects are small or very small. From a business perspective, however, since Mens E-Mail raises conversion to approximately 2.2 times
	the control level, it provides a practically meaningful effect, assuming that the cost of sending e-mails is low.
	On the primary metric, the most effective campaign is Mens E-Mail.
*/



-----2) Secondary Metric: Visit Rate

/*
    H0: The visit rate is the same across segments.
    HA: At least one segment has a different visit rate.

	Since the proportions of three groups are compared, a chi-square test is used. For the chi-square test to be applied, the conditions of independence and sufficient expected frequencies must be met.
	  1. Independence: Since customers were randomly assigned to the groups and each customer appears in only one group, the observations are assumed to be independent.
	  2. Sufficient expected frequency: The expected count in each cell must be at least 5. This is checked in the view below; the smallest expected count is 3,127.4, so the condition is met.
*/


-- Expected and observed counts are listed for applying the chi-square test.
go
create or alter view vw_segment_visit_summary as

with segment_visited_count 
as(
select segment,
	   count(case when visit=1 then 1 end ) as visited_count,
	   count(case when visit=0 then 1 end ) as non_visited_count,
	   count(visit) as total_count
from abtesting
group by segment
), pooled_rates as
(
select *,
	   visited_count*1.0/total_count as visited_rate,
	   (sum(visited_count)over())*1.0 / (sum(total_count) over())  as pooled_visited_rate,
	   (sum(non_visited_count) over())*1.0 /( sum(total_count) over() ) as pooled_non_visited_rate
from segment_visited_count
)
select *,
	  total_count*pooled_visited_rate as expected_visited,
	  total_count*pooled_non_visited_rate as expected_non_visited
from pooled_rates
go

-- The chi-square test is applied.
with chi_square_parts as
(
select * ,
		square(visited_count - expected_visited)/expected_visited as chi_visited,
		square(non_visited_count-expected_non_visited)/ expected_non_visited as chi_non_visited
from vw_segment_visit_summary
) 
select sum(chi_visited) + sum(chi_non_visited) as chi_square_stat
from chi_square_parts;

/*
	Chi-square statistic = 504.460
	Degrees of freedom (df) = (3-1)*(2-1) = 2
	p-value = 2.869178e-110  (calculated in R: abtest.R › 2.1 Visit – Chi-square test)

	Since the p-value is smaller than the significance level of 0.05, H0 is rejected.
	Accordingly, at least one segment's visit rate differs from the others.
*/

--To identify which segments the difference lies between, pairwise z-tests are applied and the p-values are adjusted with the Holm method.
with segment_pairs as
(
select p.pair_order,
	   a.segment as segment_a,
	   b.segment as segment_b,
	   a.visited_count as x1,
	   b.visited_count as x2,
	   a.total_count as n1,
	   b.total_count as n2,
	   a.visited_rate as visited_rate_a,
	   b.visited_rate as visited_rate_b
from vw_segment_pairs p
join vw_segment_visit_summary a on a.segment = p.segment_a
join vw_segment_visit_summary b on b.segment = p.segment_b
),
pooled_rates as
(
select *,
     (x1+x2)*1.0/(n1+n2) as pooled_rate
from segment_pairs
), standard_errors as
(
select *,
	sqrt(  (pooled_rate*(1-pooled_rate))/n1 + (pooled_rate*(1-pooled_rate))/n2 ) as standard_error
from pooled_rates
)
select segment_a,
	   segment_b,
	   (visited_rate_a-visited_rate_b) /standard_error as z_score
from standard_errors
order by pair_order asc;

/*
	Since the chi-square test showed that at least one segment differs, pairwise z-tests were used to examine between which pairs the difference lies.
	z-scores were calculated in SQL Server using the pooled standard error; two-sided p-values were calculated in R and adjusted with the Holm method
	(abtest.R › 2.2 Visit – Pairwise z-tests (Holm)).

	Comparison                     z        p (Holm)     Result
	Mens E-Mail - No E-Mail        22.49    1.71e-111    Mens E-Mail higher
	Womens E-Mail - No E-Mail      13.95    6.36e-44     Womens E-Mail higher
	Mens E-Mail - Womens E-Mail    8.68     3.80e-18     Mens E-Mail higher

	Since all three adjusted p-values are smaller than 0.05, the differences in visit rate
	between all segment pairs are statistically significant. Since all three z-scores are positive,
	the segments are ranked by visit rate as Mens E-Mail > Womens E-Mail > No E-Mail.

	For the visit rate as well, both e-mails are more effective than the control group;
	Mens E-Mail shows a higher visit rate than Womens E-Mail.
*/

--The magnitude of the differences is examined with confidence intervals, lift, and Cohen's h.
--Since Holm has no direct confidence interval counterpart, Bonferroni was used for the intervals.
--For three comparisons and two-sided intervals, α = 0.05 / 3 / 2 → z* = 2.394 (in R: qnorm(1 - 0.05/6)).
with pair_rates as
(
select p.pair_order,
	   p.segment_a as segment_a,
	   p.segment_b as segment_b,
	   a.visited_rate as visited_rate_a,
	   b.visited_rate as visited_rate_b,
	   a.total_count as n_a,
	   b.total_count as n_b,
	   a.visited_rate - b.visited_rate as rate_diff
from vw_segment_pairs p 
join vw_segment_visit_summary a on p.segment_a = a.segment
join vw_segment_visit_summary b on p.segment_b = b.segment
), standard_error as
(
select*,
	   sqrt(visited_rate_a*(1-visited_rate_a)/n_a + visited_rate_b*(1-visited_rate_b)/n_b) as SE
from pair_rates
),confidence_intervals as
(
select *,
	   
	   rate_diff/ visited_rate_b as lift,
	   rate_diff - SE*2.394 as lower_bound,
	   rate_diff + SE*2.394 as upper_bound
from standard_error
)	
select segment_a,
	   segment_b,
	   cast( rate_diff*100 as decimal(10,2)) as rate_diff_pp,
	   cast(lower_bound*100 as decimal(10,2))as lower_bound_pp,
	   cast(upper_bound*100 as decimal(10,2)) as upper_bound_pp,
	   cast( 2*(ASIN(sqrt(visited_rate_a))-ASIN(sqrt(visited_rate_b)) ) as decimal(10,2)) as cohens_h,
	   cast( lift*100 as decimal(10,2)) as lift_pct
from confidence_intervals
order by pair_order asc;

/*
	With the Bonferroni adjustment, the 95% confidence level applies to all three intervals simultaneously
	containing the true differences.

	Since the baseline rate is approximately 10.62%, reading the odds ratio as a "times" factor would overstate the difference.
	Therefore, Cohen's h, which compares the proportions directly, was preferred.
	Thresholds: 0.2 small, 0.5 medium, 0.8 large; values below 0.2 are considered a very small effect.

	Mens E-Mail - No E-Mail:
	The visit rate of the Mens E-Mail group is 7.66 percentage points higher than that of the control group. We can say
	with 95% confidence that the true difference lies between 6.85 and 8.47 percentage points. In relative terms, the visit rate
	is 72.14% higher, i.e., approximately 1.7 times as high. With h = 0.22, the effect is classified as small.
	This difference corresponds to approximately 77 additional visits per 1,000 customers, or approximately 68-69 based on the lower bound of the confidence interval.

	Womens E-Mail - No E-Mail:
	The visit rate of the Womens E-Mail group is 4.52 percentage points higher than that of the control group. We can say
	with 95% confidence that the true difference lies between 3.75 and 5.30 percentage points. In relative terms, the visit rate
	is 42.61% higher, i.e., approximately 1.4 times as high. With h = 0.14, the effect is very small. This difference corresponds to
	approximately 45 additional visits per 1,000 customers, or approximately 37-38 based on the lower bound of the confidence interval.

	Mens E-Mail - Womens E-Mail:
	The visit rate of the Mens E-Mail group is 3.14 percentage points higher than that of the Womens E-Mail group. We can say
	with 95% confidence that the true difference lies between 2.27 and 4.00 percentage points. In relative terms, the visit rate
	is 20.71% higher, i.e., approximately 1.2 times as high. With h = 0.08, the effect is very small.
	This difference corresponds to approximately 31 additional visits per 1,000 customers, or approximately 23 based on the lower bound of the confidence interval.

	Overall conclusion:
	Both e-mails increase the visit rate compared with the control group. The lower bounds of all three intervals are
	clearly away from zero, meaning that the differences are statistically reliable. According to the Cohen's h
	thresholds, the effects are small or very small. From a business perspective, however, Mens E-Mail creates a practically
	meaningful effect by providing approximately 77 additional visits per 1,000 customers compared with the control group.
	For the visit rate as well, the most effective campaign is Mens E-Mail, and the ranking is the same as for the primary metric
	(Mens E-Mail > Womens E-Mail > No E-Mail).
*/

-----3) Secondary Metric: Spend
/*
    H0: Mean spend is the same across segments.
    HA: At least one segment has a different mean spend.

	Since the means of three groups are compared, ANOVA is used.
	For ANOVA to be applied, the conditions of independence, normality, and equal variance must be met.
	  1. Independence: Since customers were randomly assigned to the groups and each customer appears in only one group, the observations are assumed to be independent.
	  2. Normality: Since the vast majority of spend values are zero, the data are not normally distributed. However, since each group contains more than 21,000 observations, the sampling distribution of the group means is approximately normal by the Central Limit Theorem. Therefore, extreme values that may affect the mean were additionally checked.
	  3. Equal variance: The ratio of the largest standard deviation to the smallest standard deviation should be less than 2. This is checked below; the ratio is 1.53, so the condition is met.
*/

-- To see the spend distribution, the numbers of non-spending and spending customers per segment are listed.
select segment,
	   count( case when spend =0 then 1 end) as non_spenders,
	   count( case when spend>0 then 1 end) as spenders
from abtesting
group by segment;
/*
	Segment          Non-spenders   Spenders
	Womens E-Mail    21,198         189
	Mens E-Mail      21,040         267
	No E-Mail        21,184         122

	In every segment, approximately 99% of customers had zero spend. The data are concentrated at zero and right-skewed, i.e., they are not normally distributed.
	The numbers of spending customers are the same as the numbers of converted customers in Section 1; that is, every customer with spend is a converted customer.
	Therefore, a substantial part of the difference in spend stems from the difference in conversion rate.
	Since the sample is very large, the sampling distribution of the group means is approximately normal by the Central Limit Theorem;
	therefore, what mainly needs to be checked is extreme values that may affect the mean.
*/


-- Outliers are identified among spending customers using the IQR method (upper fence = Q3 + 1.5 × IQR).
-- If zeros were included, Q1 = Q3 = 0, so every customer with spend would appear to be an outlier.
-- Since spend cannot be negative and is right-skewed, only the upper fence is checked.
with spend_quartiles as
(
select segment,
	   spend,
	   percentile_cont(0.25) within group (order by spend) over (partition by segment) as q1,
	   percentile_cont(0.75) within group (order by spend) over (partition by segment) as q3
from abtesting
where spend > 0
), fences as
(
select *,
	   q3 + 1.5*(q3 - q1) as upper_fence
from spend_quartiles
)
select segment,
	   count(*) as spenders,
	   count(case when spend > upper_fence then 1 end) as outlier_count,
	   max(spend) as max_spend,
	   max(upper_fence) as upper_fence
from fences
group by segment;

/*
	segment			spenders	outlier_count	max_spend	upper_fence
	Mens E-Mail		267			20				499.00		336.815
	No E-Mail		122			9				499.00		312.865
	Womens E-Mail	189			9				499.00		356.675
	Since there is no evidence that the outliers are data errors, they were assumed to be genuine
	purchases and were not removed from the analysis.
	In all three segments, the maximum spend is 499; this suggests that spend may have been capped (top-coded)
	at this value. Although the number of outliers is small, they may pull the mean upward;
	this should be taken into account when interpreting the differences in means.
*/

-- For the equal variance condition, the ratio of the largest to the smallest standard deviation is calculated.
with standard_deviation as
(
select segment,
	   STDEV(spend) as sd
from abtesting
group by segment
)
select max(sd)/min(sd) as sd_ratio
from standard_deviation;
-- Since the sd ratio = 1.53 < 2, the equal variance condition is met.
-- Since all three conditions are met, ANOVA is applied.
go
create or alter view vw_segment_spend_summary as 
select segment,
	   count(spend) as n,
	   avg(spend) as avg_spend,
	   stdev(spend) as sd_spend,
	   var(spend) as var_spend
from abtesting 
group by segment;
go

-- ANOVA is applied: the grand mean, sums of squares (SSG, SSE), degrees of freedom,
-- mean squares (MSG, MSE), and the F value are calculated.
with anova_parts as
(
select *, sum(n*avg_spend) over()/sum(n) over() as grand_mean
from vw_segment_spend_summary
), sums_of_squares as
(
select 
	   sum( square(avg_spend- grand_mean) * n ) as SSG,
	   sum((n-1)*var_spend) as SSE,
	   count(*)-1 as df_between,
	   (sum(n)-count(*)) as df_within
from anova_parts
) 
select SSG,SSE,df_between,df_within,
	   SSG/df_between as MSG,
	   SSE/df_within as MSE,
	   (SSG/df_between)/(SSE/df_within) as f_value
from sums_of_squares;

/*
	SSG = 6,335.68
	SSE = 14,463,503.62
	Degrees of freedom: between groups (df1) = 3 - 1 = 2, within groups (df2) = 64,000 - 3 = 63,997
	MSG = 3,167.84
	MSE = 226.00
	F = 14.02
	p-value = 8.201763e-07 (calculated in R: abtest.R › 3.1 Spend – ANOVA (F statistic))

	Since the p-value is smaller than the significance level of 0.05, H0 is rejected.
	Accordingly, at least one segment's mean spend differs from the others.
*/

--To identify which segments the difference lies between, pairwise Welch t-tests are applied and the p-values are adjusted with the Holm method.
with welch_parts as
(
select p.pair_order,
	   a.var_spend as var_a,
	   b.var_spend as var_b,
	   a.segment as segment_a,
	   b.segment as segment_b,
	   a.avg_spend as avg_a,
	   b.avg_spend as avg_b,
	   a.n as n_a,
	   b.n as n_b,
	   a.avg_spend - b.avg_spend as difference_avg,
	   sqrt(a.var_spend/ a.n + b.var_spend/b.n) as SE
from vw_segment_pairs p
join vw_segment_spend_summary a on a.segment = p.segment_a
join vw_segment_spend_summary b on b.segment = p.segment_b
)
select segment_a,
	   segment_b,
	   difference_avg / SE as t_value,
	   square(var_a/n_a + var_b/n_b)/( square(var_a/n_a)/(n_a-1) + square(var_b/n_b)/(n_b-1) ) as welch_df
from welch_parts
order by pair_order;

/*
	Since ANOVA showed that at least one segment differs, pairwise Welch t-tests were used to examine between which pairs the difference lies.
	The Welch t-test does not assume equal group variances; it uses each group's own variance.
	t values and Welch degrees of freedom were calculated in SQL Server; two-sided p-values were calculated in R and adjusted with the Holm method
	(abtest.R › 3.2 Spend – Pairwise Welch t-tests (Holm)).

	Comparison                     t       df        p (Holm)    Result
	Mens E-Mail - No E-Mail        5.30    36,671    3.49e-07    Mens E-Mail higher
	Womens E-Mail - No E-Mail      3.26    40,065    2.26e-03    Womens E-Mail higher
	Mens E-Mail - Womens E-Mail    2.16    41,585    3.05e-02    Mens E-Mail higher

	Since all three adjusted p-values are smaller than 0.05, the differences in mean spend
	between all segment pairs are statistically significant. Since all three t values are positive,
	the segments are ranked by mean spend as Mens E-Mail > Womens E-Mail > No E-Mail.
	The Mens E-Mail - Womens E-Mail difference is significant according to the Holm correction. However, the p-value is close to 0.05 and the Bonferroni confidence interval includes zero.
	Therefore, the evidence for this difference is borderline.

	For spend, both e-mails are more effective than the control group.
	Higher spend was observed in the Mens E-Mail group than in the Womens E-Mail group; however, the evidence for this difference is borderline.
*/

--The magnitude of the differences is examined with confidence intervals, lift, and Cohen's d.
--Since Holm has no direct confidence interval counterpart, Bonferroni was used for the intervals.
--For three comparisons and two-sided intervals, α = 0.05 / 3 / 2 → t* ≈ 2.394 (in R: qt(1 - 0.05/6, df); since df is very large, it is effectively the same as z*).


with pair_rates as 
(
select p.pair_order,
	   p.segment_a,
	   p.segment_b,
	   a.avg_spend as avg_a,
	   b.avg_spend as avg_b,
	   a.var_spend as var_a,
	   b.var_spend as var_b,
	   a.avg_spend- b.avg_spend as mean_difference,
	   sqrt(a.var_spend/ a.n + b.var_spend/b.n) as SE
from vw_segment_pairs p
join vw_segment_spend_summary a on a.segment = p.segment_a
join vw_segment_spend_summary b on b.segment = p.segment_b
),confidence_intervals as(
select pair_order, segment_a,segment_b,
	   mean_difference,
	   mean_difference-2.394* SE as lower_bound,
	   mean_difference+2.394* SE as upper_bound,
	   mean_difference/avg_b as lift,
	   mean_difference/ sqrt((var_a+var_b)/2) as cohens_d
from pair_rates
) 
select segment_a,
	   segment_b,
	   mean_difference,
	    lower_bound,
	   upper_bound,
	   lift*100 as lift_pct,
	   cohens_d
from confidence_intervals
order by pair_order ;
/*
	Spend is the mean spend per customer, including customers who made no purchase (zero spend).
	With the Bonferroni adjustment, the 95% confidence level applies to all three intervals jointly
	containing the true differences.

	Cohen's d was used for effect size. Thresholds: 0.2 small, 0.5 medium, 0.8 large;
	values below 0.2 are considered a very small effect.

	Mens E-Mail - No E-Mail:
	The mean spend of the Mens E-Mail group is $0.77 higher than that of the control group. We can say with 95% confidence
	that the true difference lies between $0.42 and $1.12. In relative terms, spend
	is 117.93% higher, i.e., approximately 2.2 times as high. With d = 0.05, the effect is very small. This difference corresponds to
	approximately $770 in additional spend per 1,000 customers, or $422 based on the lower bound of the interval.

	Womens E-Mail - No E-Mail:
	The mean spend of the Womens E-Mail group is $0.42 higher than that of the control group. We can say with 95% confidence
	that the true difference lies between $0.11 and $0.74. In relative terms, spend
	is 65.02% higher, i.e., approximately 1.65 times as high. With d = 0.03, the effect is very small. This difference corresponds to
	approximately $424 in additional spend per 1,000 customers, or $112 based on the lower bound of the interval.

	Mens E-Mail - Womens E-Mail:
	The mean spend of the Mens E-Mail group was observed to be $0.35 higher than that of the Womens E-Mail group.
	The difference is significant according to the Holm correction, but the Bonferroni confidence interval (-$0.04 to $0.73)
	includes zero. Since the Holm method is less conservative than Bonferroni, the two results can diverge.
	Since the evidence is borderline, the existence and magnitude of the difference should be interpreted with caution. The relative difference is 32.07%, d = 0.02.

	Overall conclusion:
	In both e-mail groups, spend per customer is higher than in the control group, and these differences
	are statistically significant. The highest mean was observed in the Mens E-Mail group.
	The difference from Womens E-Mail is significant according to Holm, but the evidence is borderline.
	Cohen's d values are very small. A possible reason for this is that most customers made no purchase
	at all, and the high variability among spenders inflates the standard deviation.
	Therefore, the dollar difference should also be taken into account when assessing the business impact.
	Information on campaign cost and profit margin is needed for a profitability assessment.
*/


-----4) Overall Summary

/*
	Group means
	Metric                 Mens E-Mail    Womens E-Mail    No E-Mail
	Conversion             1.25%          0.88%            0.57%
	Visit                  18.28%         15.14%           10.62%
	Spend (per customer)   $1.42          $1.08            $0.65

	Differences and effect sizes (pp = percentage points)
	Metric          Mens - No E-Mail                Womens - No E-Mail              Mens - Womens
	Conversion      0.68 pp (OR 2.20, small)        0.31 pp (OR 1.55, very small)   0.37 pp (OR 1.42, very small)
	Visit           7.66 pp (h 0.22, small)         4.52 pp (h 0.14, very small)    3.14 pp (h 0.08, very small)
	Spend           $0.77 (d 0.05, very small)      $0.42 (d 0.03, very small)      $0.35* (d 0.02, very small)

	* Significant according to Holm; however, the evidence is borderline because the Bonferroni confidence interval includes zero.

	Conclusion:
	In both e-mail groups, conversion, visits, and spend are higher than in the control group.
	The highest values for all three metrics were observed in the Mens E-Mail group. The advantage of Mens E-Mail
	over Womens E-Mail is statistically significant for conversion and visits;
	for spend, the evidence is borderline.
	Standardized effect sizes are small or very small. Nevertheless, the conversion rate of the Mens E-Mail
	group is approximately 2.2 times that of the control group. Based on the primary metric, conversion,
	the most effective campaign is Mens E-Mail.

	Limitations:
	- The data are from 2008; the results should not be directly generalized to current customer behavior.
	- The results cover only the 2-week follow-up period; the long-term effect is unknown.
	- Since cost and profit margin information is not available, profitability could not be assessed.
	- Since there is no customer ID, each row was assumed to be a separate customer.
*/
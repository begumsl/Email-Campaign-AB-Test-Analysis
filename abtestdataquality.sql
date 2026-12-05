/*			A/B TEST DATA QUALITY AND EXPERIMENT VALIDITY

Before the analysis, the reliability of the data and the experimental setup is checked.
Part 1: Data Quality
Part 2: Experiment Validity
The analysis results are in the abtest.sql file.
*/

------1: DATA QUALITY

-- A working copy (abtesting) was created to preserve the raw table.
-- select * into abtesting from [Kevin_Hillstrom_MineThatData_E-MailAnalytics_DataMiningChallenge_2008.03.20];

-- 1.1 Row count and duplicate check
select count(*) from abtesting;
-- Total row count: 64,000

with duplicate_values as
(
select *,
	   ROW_NUMBER() over (partition by recency, history_segment,history,mens,womens,zip_code,newbie,channel,segment,visit,conversion,spend
						  order by(select null)) as ranks
from abtesting
)
select  segment,
		count(segment) as segment_count,
		count( case when history= 29.99 then 1 end ) as history_count,
		count( case when spend > 0 then 1 end ) as spend_count
from duplicate_values
where ranks>1
group by segment;
/*
	Since the data has no primary key, records that are identical across all columns were identified with ROW_NUMBER.
	Excluding the first row of each group, 6,562 duplicate rows were found.
	Of these 6,562 duplicate rows, 6,530 have history = 29.99, and none of them has any spend.
	Since the data has no customer ID and these rows are distributed similarly across the groups, they were assumed to be
	different customers with the same characteristics rather than recording errors, and they were not removed from the data.
*/

-- 1.2 NULL check
select  count(*) - count(recency) as recencynull,
		count(*) - count(history_segment) as history_segmentnull,
		count(*) - count(history) as historynull,
		count(*) - count(mens) as mensnull,
		count(*) - count(womens) as womensnull,
		count(*) - count(zip_code) as zip_codenull,
		count(*) - count(newbie) as newbienull,
		count(*) - count(channel) as channelnull,
		count(*) - count(segment) as segmentnull,
		count(*) - count(visit) as visitnull,
		count(*) - count(conversion) as conversionnull,
		count(*) - count(spend) as spendnull
from abtesting; 
-- No column contains NULL values.

-- 1.3 Categorical value check
-- The values and frequencies of each categorical column were examined.
-- Apart from the typo 'Surburban' in the zip_code column, no unexpected values were observed.
select count(*),recency
from abtesting
group by recency;

select count(*),history_segment
from abtesting
group by history_segment;

select count(*),mens
from abtesting
group by mens;

select count(*),womens
from abtesting
group by womens;

select count(*),zip_code
from abtesting
group by zip_code;

-- The value 'Surburban' is corrected to 'Suburban'.
UPDATE abtesting
SET zip_code = REPLACE(zip_code,'Surburban', 'Suburban')
WHERE zip_code='Surburban';

select count(*),newbie
from abtesting
group by newbie;

select count(*),channel
from abtesting
group by channel;

select count(*), segment
from abtesting
group by segment;

select count(*),visit
from abtesting
group by visit;

select count(*),conversion
from abtesting
group by conversion;

-- 1.4 Numeric range check
-- history ranges from 29.99 to 3,345.93, and spend ranges from 0.00 to 499.00. There are no negative values.
select min(history),
	   max(history)
from abtesting;

select min(spend),
	   max(spend)
from abtesting;

-- The minimum and maximum history values within each history_segment are consistent with the segment's range.
select history_segment,
	   min(history),
	   max(history)
from abtesting
group by history_segment
order by history_segment asc;

-- 1.5 Logical consistency
-- Three conditions were checked: conversion without a visit, spend without a conversion, and conversion with zero spend.
-- No inconsistent rows were found.
select count(*) from abtesting
where visit=0 and conversion=1 ;

select count(*) from abtesting
where conversion=0 and spend>0;

select count(*) from abtesting
where conversion=1 and spend=0;

-- The distribution of product categories was examined.
select count(*) from abtesting
where mens=0 and womens= 1;

select count(*) from abtesting
where mens=1 and womens=0;

select count(*) from abtesting
where mens=1 and womens=1;

select count(*) from abtesting
where mens=0 and womens=0;
/*
	Product category distribution (number of customers):
	Purchased only women's products : 28,734
	Purchased only men's products   : 28,818
	Purchased from both categories  : 6,448
	Purchased from neither category : 0
*/


------2: EXPERIMENT VALIDITY
-- 2.1 SRM check
/*
    H0: Customers were assigned to the groups in the planned 1:1:1 ratio.
    HA: The observed group proportions differ from the planned ratio (SRM is present).

	A chi-square goodness-of-fit test is used to check whether the groups were assigned in the planned ratio.
*/

with tbl as
(
select segment,
	   count(*) as segment_count,
	   sum(count(*)) over()*1.0 / 3 as expected_count
from abtesting
group by segment
)
select 
	   sum(square(segment_count-expected_count)/expected_count) as chi_square_stat
from tbl;
/*
	No E-Mail     : 21,306 customers (control group)
	Womens E-Mail : 21,387 customers
	Mens E-Mail   : 21,307 customers
	Expected number of customers in each group: 21,333.33

	Chi-square statistic = 0.203
	Degrees of freedom (df) = 3 - 1 = 2
	p-value = 0.904  (calculated in R: abtest.R › 0.1 SRM – Chi-square goodness-of-fit)

	In SRM checks, a threshold of p < 0.001 is commonly used to keep the risk of false alarms low.
	Since the p-value is greater than this threshold, H0 is not rejected. The difference between the group sizes
	was observed to be consistent with random variation, and no evidence of a problem in the assignment process was found.
*/


-- 2.2 Balance check
-- Whether the groups had similar characteristics before the e-mail was sent is examined.

-- The distribution of history is examined.
select distinct segment,
	   avg(history) over (partition by segment) as historyavg,
	   PERCENTILE_CONT(0.5) within group(order by history) over(partition by segment ) as historymedian
from abtesting;
/*
	Segment          Mean history        Median history
	Mens E-Mail      242.84              157.22
	Womens E-Mail    242.54              160.09
	No E-Mail        240.88              156.66

	The mean and median of history were observed to be similar across the groups.
*/

-- The distribution of product history proportions is examined.
select segment,
	  cast(sum(cast(mens as int))*100.0/ Count(*) as decimal(10,2)) as menpercentage,
	  cast(sum(cast(womens as int))*100.0/count(*) as decimal(10,2)) as womenpercentage
from abtesting
group by segment;
/*
	segment			mens(%)		womens(%)
	Womens E-Mail	54.89		55.01
	Mens E-Mail		55.09		55.14
	No E-Mail		55.32		54.76

	Product history proportions were observed to be similar across the groups.
*/

--The distribution of the new customer proportion is examined.
select segment,
	  sum(cast(newbie as int))*100.0/ Count(*) as newuserpercentage 
from abtesting
group by segment;

/*
	segment			newbie(%)
	Womens E-Mail	50.32
	Mens E-Mail		50.15
	No E-Mail		50.19

	The proportion of new customers (newbie) was observed to be similar across the groups.
*/

-- SMD
/*
	The magnitude of the differences between groups is measured with the standardized mean difference (SMD).
	Since even small differences can be statistically significant in large samples, p-values are not used.
	|SMD| < 0.1 is considered balanced.
*/
go
create or alter view vw_segment_pairs as
select * from ( values (1,'Mens E-Mail','No E-Mail'),
					   (2,'Womens E-Mail','No E-Mail'),
					   (3,'Mens E-Mail','Womens E-Mail') ) as t(pair_order,segment_a,segment_b)
go

with unpivoted as
(
select variable_name,value,segment
from abtesting ab
cross apply ( values ('recency',cast(ab.recency as float)),
					 ('history',cast(ab.history as float)),
					 ('mens', cast(ab.mens as float)),
					 ('womens',cast(ab.womens as float)),
					 ('newbie',cast(ab.newbie as float)),
					 ('zip_code_Suburban', case when ab.zip_code='Suburban' then 1.0 else 0 end),
					 ('zip_code_Rural', case when ab.zip_code='Rural' then 1.0 else 0 end),
					 ('zip_code_Urban', case when ab.zip_code='Urban' then 1.0 else 0 end),
					 ('channel_Phone', case when ab.channel='Phone' then 1.0 else 0 end),
					 ('channel_Web', case when ab.channel='Web' then 1.0 else 0 end),
					 ('channel_Multichannel', case when ab.channel='Multichannel' then 1.0 else 0 end)
				    	) as t(variable_name,value) 
),summary as
(
select segment,
	   variable_name,
	   avg(value) as mean_value,
	   stdev(value) as sd_value
from unpivoted
group by segment,variable_name
)
select p.pair_order,
	   p.segment_a,
	   p.segment_b,
	   a.variable_name,
	   cast((a.mean_value-b.mean_value)/sqrt((square(a.sd_value)+square(b.sd_value))/2)  as decimal(10,3))as smd
from vw_segment_pairs p
join summary a on a.segment = p.segment_a
join summary b on b.segment = p.segment_b and a.variable_name = b.variable_name
order by a.variable_name,p.pair_order;
/*
	A total of 33 SMDs were calculated for 11 variables (2 numeric, 9 binary indicators) and 3 comparisons.
	history_segment was not added separately because it is derived from history.
	Largest |SMD| = 0.017 (channel_Phone, Mens E-Mail - Womens E-Mail).

	All absolute values are below the 0.1 threshold. The groups were observed to be balanced in terms of
	pre-assignment characteristics. Together with the SRM result, this finding is consistent with randomization.
*/

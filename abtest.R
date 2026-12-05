# ---- 0.1 SRM – Chi-square goodness-of-fit ----
x2_srm <- 0.202531250003165
df_srm <- 2

p_value_srm <- pchisq(x2_srm, df = df_srm, lower.tail = FALSE)
p_value_srm

# ---- 1.1 Conversion – Chi-square test ----
# Tests whether there is an overall difference in conversion rates among the three segments.

x2_conversion <- 55.2580399332296
df_conversion <- 2

p_value_conversion <- pchisq(x2_conversion, df = df_conversion, lower.tail = FALSE)
p_value_conversion

# ---- 1.2 Conversion – Pairwise z-tests (Holm) ----
# Identifies which segment pairs differ significantly in conversion rate.

z_conversion <- data.frame(
  segment_a = c("Mens E-Mail", "Womens E-Mail", "Mens E-Mail"),
  segment_b = c("No E-Mail",   "No E-Mail",     "Womens E-Mail"),
  z         = c(7.38511579079159, 3.77956249802643, 3.71258656744664)
)

z_conversion$p_value     <- 2 * pnorm(-abs(z_conversion$z))
z_conversion$p_holm      <- p.adjust(z_conversion$p_value, method = "holm")
z_conversion$significant <- z_conversion$p_holm < 0.05
z_conversion$higher_segment <- ifelse(z_conversion$z > 0,z_conversion$segment_a, z_conversion$segment_b)

z_conversion

# ---- 2.1 Visit – Chi-square test ----
# Tests whether there is an overall difference in visit rates among the three segments.

x2_visit <- 504.460669035635
df_visit <- 2

p_value_visit <- pchisq(x2_visit, df = df_visit, lower.tail = FALSE)
p_value_visit

# ---- 2.2 Visit – Pairwise z-tests (Holm) ----
# Identifies which segment pairs differ significantly in visit rate.

z_visit <- data.frame(
  segment_a = c("Mens E-Mail", "Womens E-Mail", "Mens E-Mail"),
  segment_b = c("No E-Mail",   "No E-Mail",     "Womens E-Mail"),
  z         = c(22.4860415961967, 13.9491813680555, 8.68455855484828)
)

z_visit$p_value     <- 2 * pnorm(-abs(z_visit$z))
z_visit$p_holm      <- p.adjust(z_visit$p_value, method = "holm")
z_visit$significant <- z_visit$p_holm < 0.05
z_visit$higher_segment <- ifelse(z_visit$z > 0, z_visit$segment_a, z_visit$segment_b)

z_visit

# ---- 3.1 Spend – ANOVA (F statistic) ----
f_spend   <- 14.0168156112678
df1_spend <- 2       # between groups: k - 1
df2_spend <- 63997   # within groups:  N - k

p_value_spend <- pf(f_spend, df1 = df1_spend, df2 = df2_spend, lower.tail = FALSE)
p_value_spend

# ---- 3.2 Spend – Pairwise Welch t-tests (Holm) ----
# Identifies which segment pairs differ significantly in mean spend.

t_spend <- data.frame(
  segment_a = c("Mens E-Mail", "Womens E-Mail", "Mens E-Mail"),
  segment_b = c("No E-Mail",   "No E-Mail",     "Womens E-Mail"),
  t         = c(5.300139285102, 3.25636991921682, 2.16401825792419),
  df        = c(36671.1579773605, 40064.8844065307, 41584.5884832084)
)

t_spend$p_value     <- 2 * pt(-abs(t_spend$t), df = t_spend$df)
t_spend$p_holm      <- p.adjust(t_spend$p_value, method = "holm")
t_spend$significant <- t_spend$p_holm < 0.05
t_spend$higher_segment <- ifelse(t_spend$t > 0, t_spend$segment_a, t_spend$segment_b)

t_spend
# Test data

`upworthy_effects.json`: 3,000 real wording tests, each the click rates of
three alternative headlines shown to 1,000+ real readers, divided by their
mean (so 1.2 = 20% better than average). Derived from the confirmatory set
of the Upworthy Research Archive (Matias, Munger, Le Quere & Ebersole,
*Scientific Data* 8, 195, 2021; https://osf.io/jd64p/), CC BY 4.0.
Used by `test/real_data_test.dart` to check the offer model on how much
wording really matters to people.

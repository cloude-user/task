import pandas as pd

d = pd.read_csv("ecommerce_customer_data.csv", keep_default_na=False, na_values=[""])
print("Start:", len(d), d.shape[1])

d = d.drop_duplicates()
print("After drop_duplicates:", len(d), d.shape[1])

d = d.drop(columns=["unused_feature", "customer_id", "status"])
d["engagement_score"] = 0.7 * d.pages_visited + 0.3 * d.time_spent_minutes
print("Final:", len(d), d.shape[1])

"""
H&M project: make a 1-in-16 customer sample.

Why: the full sales file is about 3.3 GB and Excel cannot open it.
How: keep every customer whose ID ends in "0" (about 1 in 16, because IDs
     are hexadecimal), and keep ALL purchases made by those customers, so
     each customer's full history is preserved.

Before running:
  1. Install pandas:  pip install pandas
  2. Put customers.csv and transactions_train.csv (from Kaggle) in a folder
     called "raw" inside your project folder.
  3. Create an empty folder called "cleaned" in the same project folder.
  4. Change BASE below to your project folder.

Output (in the "cleaned" folder):
  customers_sample.csv      about 85,405 rows
  transactions_sample.csv   about 1,981,580 rows
"""

import pandas as pd

# CHANGE THIS to your own project folder
BASE = r"C:\Users\your-name\Downloads\PROJECTS\HM_Project"

# Read everything as text (dtype=str) so customer and article IDs keep their leading zeros.

# 1) Customers: keep IDs that end in "0"
customers = pd.read_csv(BASE + r"\raw\customers.csv", dtype=str)
customers = customers[customers["customer_id"].str.endswith("0")]
customers.to_csv(BASE + r"\cleaned\customers_sample.csv", index=False)
print("customers:", len(customers))

# 2) Transactions: read in chunks of 500,000 rows so memory is never full
total = 0
first_chunk = True
for chunk in pd.read_csv(BASE + r"\raw\transactions_train.csv", dtype=str, chunksize=500000):
    sample = chunk[chunk["customer_id"].str.endswith("0")]
    sample.to_csv(
        BASE + r"\cleaned\transactions_sample.csv",
        mode="w" if first_chunk else "a",   # first chunk creates the file, the rest add to it
        header=first_chunk,                 # write the column names only once
        index=False,
    )
    first_chunk = False
    total += len(sample)

print("transactions:", total)

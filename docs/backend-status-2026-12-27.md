# Reps app: live backend check (2026-12-27)

Checked against `api.alfaysalerp.com`, logged in as test user `ns_fay`. Requests were read-only, over HTTPS.
`ns_gehan` could not log in: "The user is linked to another mobile". Its phone link was not changed.

## Deployed and working as the app expects
| Request | Endpoint | Result |
|---|---|---|
| Previous-sale button (returns) | `POST nsbase/getlastitemsale` | **Done.** `{"found":true,"docdate":"2026-06-01","docno":"2000361"}` / `{"found":false}`; accepts padded customer ids |
| 6519 live balance | `POST ledger/getNoofRows` | **Works.** `balance` = openbal + debit − credit (closing balance to `todate`) |
| 5263 discount option | `users/MobAuthenticate` → `mysetting.dontsavegreatersaledis` | **Already sent** under this name. The app now reads it (it was looking for `limitdistocustdis`) |

## Still owed by the backend
| Request | Endpoint | What is missing |
|---|---|---|
| **6518** part number in item search | `GET nsbase/getinvenitembal` | No part-number field. Rows only have id, name, price, qty, barcode, hasserialno, unitid, unitname, factor, discountcatid. Add **`partno`** |
| **6519** balance offline | `GET nsbase/getclients` | No `balance`. Optional: the app uses the ledger online, but shows "غير متاح" offline |
| **6544** location on ERP Customers screen | `getclients` / ERP web | `getclients` has no `latitude`/`longitude`. Whether `updatelocation`/`addnew` save the coordinates was **not tested** (it writes real data). The web Customers screen was not reachable from here |

## Please confirm
- **5263:** is `dontsavegreatersaledis` the option "لا يمكن وضع نسبة خصم أكبر من خصم البيع"?
  There is also `dontsavemaxdiscust`. Both are `false` for ns_fay.
- **7079:** every item for ns_fay has factor 1, and item 1001453 isn't in its data. The box/carton fix needs a check on
  Al Zohour's data (kareemk).

## App fixes made from this check
- Reads `dontsavegreatersaledis` for the 5263 option.
- Trims customer ids. The API pads them (`"1000001              "`), which made the 5263 check
  treat every customer's sales discount as 0%.

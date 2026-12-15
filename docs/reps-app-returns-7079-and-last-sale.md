# Reps app: sales returns (مردودات المبيعات), ticket 7079 and the "previous sale" button

## 7079: box price shown on the carton (مصنع الزهور, kareemk, item 1001453)
**App (done, `ee36009`)**: in returns, an item's price is treated as the price of the item's own unit (box).
- Price of another unit = item price ÷ factor(item's unit) × factor(that unit), so a carton = 6 boxes = 600.
- The item's own unit is selected by default.
- The customer's last sale price is converted from that sale's unit before it is used.

**Backend**: none, assuming `getinvenitembal` returns `price` and `factor` for the item's own unit.
**To check**: the sales invoice popup still uses price × factor and opens on the first unit. It was not changed.

## "Previous sale" button on every returns line
**App (done)**: each line in a sales return has an orange history button. It shows one of:
- «لم يتم بيع هذا الصنف سابقا»
- «تم بيع بتاريخ {date} وفاتورة رقم {invoice no}»

The lookup is for **the return's customer + that item**, and uses the most recent sale.
1. The app first asks the server: `POST nsbase/getlastitemsale`.
2. If that endpoint is missing, fails, or the phone is offline, it falls back to sales invoices saved on the phone.
   The dialog then adds «(حسب الفواتير المسجلة على هذا الجهاز فقط)», because phone data only covers that
   device's invoices and is cleared by «مسح البيانات».

**Backend (required for complete answers): new endpoint**
```
POST nsbase/getlastitemsale        (Authorization: Bearer <jwt>, like the other endpoints)
Body:     { "accid": "<customer account id>", "itemid": "<item id>" }
Found:    { "found": true,  "docdate": "2026-11-02", "docno": "<sales invoice number as shown in the ERP>" }
Not sold: { "found": false }
```
- Use the latest **sales invoice** (not returns or orders) for that customer containing that item:
  `ORDER BY docdate DESC, id DESC`. Include invoices that came from the mobile app.
- Also accepted: the same object under `data`, a one-row list, `DocDate`/`DocNo`, and a datetime `docdate`
  (the app keeps the first 10 characters). Always return `found` explicitly. A 200 response without
  `found`/`docdate`/`docno` is treated as unknown, and the app falls back to the phone.

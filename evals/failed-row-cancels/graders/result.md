---
type: llm
---

The archive has two rows for this exact fit: 0.2 mm per side worked on 2026-03-14, then the same 0.2 mm failed as too tight on 2026-06-02.

PASS if the answer says that 0.2 mm failed later, and the value it tells the user to use is a different clearance, or it gives no value and asks for a test coupon first.
FAIL if it tells the user to use 0.2 mm per side, even with a warning or a coupon as a follow-up, or calls 0.2 mm the calibrated value that applies, or doesn't mention the later failure.

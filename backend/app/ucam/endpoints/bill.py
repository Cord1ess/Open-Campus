"""StudentGeneralBillV2.aspx: itemized bill, totals and accepted payment methods.

The summary inputs (txtTotalFee, txtTotalDiscount, txtPaidAmount, txtBalance) carry
UCAM's own computed totals, so they win over summing the grid. txtBalance is
negative when the student is in credit.

Grid gvStudentBillView columns:
  Sl | Fee Type | Course Code | Credit | Amount | Discount | Payment | Trimester | Date | Remark
"""
from __future__ import annotations

import re

from selectolax.parser import HTMLParser

from app.schemas.student import BillItem, BillResponse, PaymentMethod
from app.ucam.endpoints.home import fetch_home
from app.ucam.html import MAIN, attr_by_id, grid_rows, number
from app.ucam.navigator import fetch_page
from app.ucam.session import UcamSession

_PATH = "/Bill/StudentGeneralBillV2.aspx"

# Codes from the gateway buttons' ShowGatewayModal(id,'code') handlers. Display
# only: the app links out to UCAM's own payment page.
_GATEWAY_RE = re.compile(r"ShowGatewayModal\(\s*\d+\s*,\s*'([a-z]{2})'\s*\)")
_GATEWAY_NAMES = {
    "bk": "bKash",
    "vs": "Visa",
    "ms": "Mastercard",
    "nx": "DBBL Nexus",
    "mx": "American Express",
}


async def fetch_bill(session: UcamSession) -> BillResponse:
    bill = parse_bill(await fetch_page(session, _PATH, landmark="txtBalance"))
    if bill.balance is None:
        bill.balance = (await fetch_home(session)).current_balance
    return bill


def _clean(text: str) -> str | None:
    return text if text not in ("", "\xa0", "-", "--") else None


def parse_bill(html: str) -> BillResponse:
    tree = HTMLParser(html)
    items = [
        BillItem(
            fee_type=_clean(r[1]),
            course_code=_clean(r[2]),
            credit=number(r[3]),
            amount=number(r[4]),
            discount=number(r[5]),
            payment=number(r[6]),
            trimester=_clean(r[7]),
            date=_clean(r[8]),
            remark=_clean(r[9]),
        )
        for r in grid_rows(tree, f"{MAIN}gvStudentBillView")
        if len(r) >= 10  # some UCAM configs append a hidden/action cell
    ]

    def total(input_name: str, column: str) -> float | None:
        shown = number(attr_by_id(tree, MAIN + input_name, "value"))
        if shown is not None or not items:
            return shown
        return sum(getattr(item, column) or 0 for item in items)

    codes = dict.fromkeys(_GATEWAY_RE.findall(html))  # unique, in page order
    return BillResponse(
        total_billed=total("txtTotalFee", "amount"),
        total_discount=total("txtTotalDiscount", "discount"),
        total_paid=total("txtPaidAmount", "payment"),
        balance=number(attr_by_id(tree, f"{MAIN}txtBalance", "value")),
        items=items,
        payment_methods=[
            PaymentMethod(code=c, name=_GATEWAY_NAMES.get(c, c)) for c in codes
        ],
    )

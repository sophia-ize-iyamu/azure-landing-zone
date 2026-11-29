"""Azure Landing Zone as Code: the README's figures and table, typeset like a LaTeX paper.

Writes docs/figure1_architecture.svg, docs/figure2_pipeline.svg and docs/table1_controls.svg.
Usage: python make_figures.py
"""
import os

import paperfig as pf
from paperfig import BODY, GREY, SMALL, Page

HERE = os.path.dirname(os.path.abspath(__file__))
DOCS = os.path.join(HERE, "docs")
pf.set_salt("azure-landing-zone")


def figure1():
    W, H = 620, 392
    p = Page(W, H)
    p.box(16, 26, W - 32, 304, dashed=True, color=GREY)
    p.text(16, 21, "Subscription", SMALL, color=GREY)
    p.text(30, 44, [("Policy: Canadian regions only; an owner tag on every resource group; secure transfer for "
                     "storage", "r")], SMALL, color=GREY)
    p.text(30, 56, [("Budget: email at 80% of actual and 100% of forecast monthly spend", "r")], SMALL, color=GREY)
    groups = [("rg-lz-network-dev", 30, 200), ("rg-lz-shared-dev", 250, 170), ("rg-lz-workload-dev", 440, 150)]
    for name, x, w in groups:
        p.box(x, 70, w, 248)
        p.text(x + 6, 84, [(name, "t")], SMALL)
    # network resource group
    p.label_box(130, 96, 170, 26, "Hub network")
    p.text(130, 132, [("10.0.0.0/16", "t")], SMALL, "center", color=GREY)
    p.label_box(130, 168, 170, 26, "Spoke network")
    p.text(130, 204, [("snet-workload", "t"), (", ", "r"), ("snet-private-endpoints", "t")], SMALL, "center",
           color=GREY)
    p.arrow([(118, 140), (118, 168)])
    p.arrow([(142, 168), (142, 140)])
    p.text(150, 158, "peered both ways", SMALL, color=GREY)
    p.label_box(130, 246, 170, 26, "Private DNS zones")
    p.text(130, 282, "vault and blob, linked to both", SMALL, "center", color=GREY)
    p.text(130, 294, "networks", SMALL, "center", color=GREY)
    # shared resource group
    p.label_box(335, 110, 130, 26, "Key Vault")
    p.text(335, 146, "RBAC, public access off", SMALL, "center", color=GREY)
    p.label_box(335, 230, 130, 26, "Log Analytics")
    p.text(335, 266, "logs from the security", SMALL, "center", color=GREY)
    p.text(335, 278, "groups, vault and blob", SMALL, "center", color=GREY)
    # workload resource group
    p.label_box(515, 110, 120, 26, "Storage account")
    p.text(515, 146, "TLS 1.2, no shared keys,", SMALL, "center", color=GREY)
    p.text(515, 158, "public access off", SMALL, "center", color=GREY)
    p.text(515, 250, "Contributor for the", SMALL, "center", color=GREY)
    p.text(515, 262, "workload team only", SMALL, "center", color=GREY)
    # private endpoints from the spoke
    p.arrow([(215, 176), (238, 176), (238, 123), (270, 123)])
    p.arrow([(215, 188), (428, 188), (428, 123), (455, 123)])
    p.text(258, 202, "private endpoints", SMALL, color=GREY)
    # diagnostic logs
    p.arrow([(335, 152), (335, 230)], dashed=True)
    p.arrow([(515, 166), (515, 200), (380, 200), (380, 230)], dashed=True)
    cap = [("Resources the template deploys into one subscription. Key Vault and storage have public network "
            "access disabled, so the only way in is a private endpoint in the spoke network, resolved through the "
            "private DNS zones. Dashed arrows are diagnostic logs.", "r")]
    p.caption(352, "Figure 1:", pf.caption_lines("Figure 1:", cap, W))
    return p.save(os.path.join(DOCS, "figure1_architecture.svg"))


def figure2():
    W, H = 620, 560
    p = Page(W, H)
    cx, bw, bh, nx = 170, 190, 26, 290
    steps = [
        ("Pull request", 20, [[("Bicep change on a branch", "r")]]),
        ("Validate", 76, [[("bicep build", "t"), (" to ", "r"), ("arm/main.json", "t"), (", ", "r"),
                           ("bicep lint", "t"), (",", "r")], [("25 Pester tests on the compiled template", "r")]]),
        ("What-if", 132, [[("az deployment sub what-if", "t")],
                          [("previews every create, change and delete", "r")]]),
    ]
    for label, y, note in steps:
        p.label_box(cx, y, bw, bh, label)
        for i, ln in enumerate(note):
            p.text(nx, y + 10 + i * 11.5, ln, SMALL, color=GREY)
    for a, b in ((20, 76), (76, 132)):
        p.arrow([(cx, a + bh), (cx, b)])
    ay = 214
    p.arrow([(cx, 132 + bh), (cx, ay - 22)])
    p.diamond(cx, ay, 150, 44)
    p.text(cx, ay + 3.5, "Approved", BODY, "center")
    p.text(nx, ay - 3, "Azure DevOps environment check;", SMALL, color=GREY)
    p.text(nx, ay + 8.5, "main branch only", SMALL, color=GREY)
    p.arrow([(cx - 75, ay), (40, ay), (40, 33)])
    p.text(46, ay - 5, "no", SMALL)
    p.arrow([(40, 33), (cx - bw / 2, 33)])
    dy = 270
    p.arrow([(cx, ay + 22), (cx, dy)])
    p.text(cx + 5, ay + 22 + 15, "yes", SMALL)
    p.label_box(cx, dy, bw, bh, "Deploy")
    p.text(nx, dy + 15, [("az deployment sub create", "t")], SMALL, color=GREY)
    cy = 326
    p.arrow([(cx, dy + bh), (cx, cy)])
    p.label_box(cx, cy, bw, bh, "Check live controls")
    p.text(nx, cy + 10, [("Test-LandingZone.ps1", "t"), (" reads the deployed", "r")], SMALL, color=GREY)
    p.text(nx, cy + 21.5, "resources with Az PowerShell", SMALL, color=GREY)
    ky = 408
    p.arrow([(cx, cy + bh), (cx, ky - 22)])
    p.diamond(cx, ky, 150, 44)
    p.text(cx, ky + 3.5, "All checks pass", BODY, "center")
    p.arrow([(cx, ky + 22), (cx, 464)])
    p.text(cx + 5, ky + 22 + 15, "yes", SMALL)
    p.label_box(cx, 464, bw, bh, "Done")
    p.arrow([(cx + 75, ky), (nx + 40, ky)])
    p.text(cx + 82, ky - 5, "no", SMALL)
    p.label_box(nx + 110, ky - bh / 2, 140, bh, "Run fails")
    p.text(nx + 40, ky + bh / 2 + 12, "fix forward or roll back (runbook)", SMALL, color=GREY)
    cap = [("Change process. The pipeline never deploys a change that fails the template tests, and a person "
            "approves the what-if output first. The live check also catches settings changed by hand in the "
            "portal.", "r")]
    p.caption(520, "Figure 2:", pf.caption_lines("Figure 2:", cap, W))
    return p.save(os.path.join(DOCS, "figure2_pipeline.svg"))


def table1():
    W = 620
    col = [30, 360, 490]
    rows = [
        ("Key Vault: public access off, RBAC, soft delete", "yes", "yes"),
        ("Storage: TLS 1.2, HTTPS only, no anonymous or shared-key access, public access off", "yes", "yes"),
        ("Every network security group ends in an inbound deny-all rule", "yes", "yes"),
        ("No SSH, RDP or any-port rule open to the internet", "yes", "yes"),
        ("Private endpoints for the vault and Blob storage", "yes", "yes"),
        ("Policy assignments at the subscription (4)", "yes", "yes"),
        ("Resource groups in Canada with an owner tag", "yes", "yes"),
        ("Diagnostic logs sent to Log Analytics", "yes", "not checked"),
        ("Monthly budget with 2 alerts", "yes", "not checked"),
        ("Workload team is Contributor on its own resource group only", "yes", "not checked"),
    ]
    body = [[pf.cell(c, 320), pf.cell(t, 110), pf.cell(l, 110)] for c, t, l in rows]
    title = [("Controls and where each is checked. Template tests run on every pull request with no Azure sign-in; "
              "live checks run after each deployment.", "r")]
    return pf.table(os.path.join(DOCS, "table1_controls.svg"), "Table 1:", title,
                    ["Control", "Template test", "Live check"], body, col, W)


if __name__ == "__main__":
    for f in (figure1, figure2, table1):
        print(f())

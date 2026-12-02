// Bangla <-> English switcher. The UI is written in Bangla; English is applied by translating
// rendered text and placeholders from the dictionary below. Add new strings here to translate them.
import { useEffect, useState } from "react";

export const EN: Record<string, string> = {
  "| তারিখ:": "| Date:", "| রোগী:": "| Patient:", "অনুমোদন / চালু": "Approve / Activate", "অনুমোদনকারী:": "Authorized by:",
  "অন্যান্য": "Other", "অন্যান্য আয়": "Other income", "অপেক্ষায়": "Pending", "অবস্থা": "Status", "অর্জিত": "Accrued",
  "অ্যাকাউন্ট": "Account", "অ্যাডমিন": "Admin", "আগে থেকে অ্যাকাউন্ট আছে? লগইন": "Already have an account? Log in",
  "আগের রোগী খুঁজুন (নাম / মোবাইল / ID)": "Find existing patient (name / mobile / ID)", "আনুমানিক লাভ": "Estimated profit",
  "আনুমানিক লাভ = নিট বিলিং + অন্যান্য আয় − পরিচালন ব্যয় − কমিশন অর্জিত। টেস্টের অভ্যন্তরীণ খরচ ধরা নেই। কমিশন পরিশোধ এখানে ব্যয় নয়, তাই দুবার গণনা হয় না।":
    "Estimated profit = net billing + other income − operating expenses − commission accrued. Internal test costs are not included. A commission payment is not an expense here, so it is never counted twice.",
  "আপনার ইমেইলে একটি যাচাই লিংক পাঠানো হয়েছে। লিংকে চাপ দিয়ে এসে লগইন করুন।": "A verification link was sent to your email. Click it, then log in.",
  "আপনার নাম": "Your name",
  "আপনার নিবন্ধন অনুমোদনের অপেক্ষায় আছে। অনুমোদন হলে এখানে এসে আবার লগইন করুন।": "Your registration is awaiting approval. Log in again here once it is approved.",
  "আয়": "Income", "আয়-ব্যয়": "Income & Expenses", "ইমেইল": "Email", "উচ্চ": "High", "উপরে": "Above",
  "এই মাসের নিট বিলিং": "Net billing this month",
  "এই ল্যাবের অ্যাকাউন্ট স্থগিত আছে। সহায়তার জন্য সরবরাহকারীর সাথে যোগাযোগ করুন।": "This lab's account is suspended. Contact the provider for help.",
  "একক": "Unit", "এখন পেমেন্ট": "Pay now", "কমিশন": "Commission", "কমিশন অর্জিত": "Commission accrued", "কমিশন চালু": "Enable commission",
  "কমিশন চালু (আগে প্রযোজ্য আইন ও পেশাগত নিয়মে বৈধতা যাচাই করুন)": "Enable commission (first verify it is lawful under applicable law and professional rules)",
  "কমিশন বন্ধ আছে। সেটিংসে চালু করার আগে প্রযোজ্য আইন ও পেশাগত নিয়মে বৈধতা যাচাই করুন। বন্ধ থাকলে নতুন কমিশন জমা হয় না।":
    "Commission is off. Before enabling it in Settings, verify it is lawful under applicable law and professional rules. While off, no new commission accrues.",
  "কোড": "Code", "কোনো অমিল নেই": "No discrepancies", "ক্যাটাগরি": "Category", "ক্যাটাগরি, পরিমাণ ও অ্যাকাউন্ট দিন": "Enter category, amount and account",
  "ক্যাটালগ": "Catalog", "ক্যাশবুক": "Cashbook", "চালু": "Active", "টেস্ট (একটি টোকেনে একাধিক)": "Tests (several per token)",
  "টোকেন": "Token", "টোকেন তৈরি": "Create token", "টোকেন রসিদ": "Token receipt", "টোকেন:": "Token:", "ঠিকানা": "Address",
  "ডাক্তার": "Doctor", "ডাক্তারের কমিশন সেটিং": "Doctor commission settings", "ডিসকাউন্ট": "Discount", "ডিসকাউন্ট:": "Discount:",
  "ডিসকাউন্টের আগে": "Before discount", "ডিসকাউন্টের পরে": "After discount", "তারিখ": "Date", "তৈরি করুন": "Create", "দিন": "Days",
  "ধরন": "Type", "নতুন টেস্ট": "New test", "নতুন টোকেন": "New token", "নতুন ডাক্তার": "New doctor", "নতুন দোকান নিবন্ধন": "New shop registration",
  "নতুন দোকান? নিবন্ধন করুন": "New shop? Register", "নতুন ল্যাব তৈরি": "Create new lab", "নাম": "Name", "নিচে": "Below", "নিট": "Net", "নিট:": "Net:",
  "নিবন্ধন করুন": "Register", "নিম্ন": "Low", "নির্দিষ্ট": "Fixed", "নির্বাচিত:": "Selected:", "পরিচালন ব্যয়": "Operating expenses",
  "পরিমাণ": "Amount", "পরিমাণ ও অ্যাকাউন্ট দিন": "Enter amount and account", "পরিশোধ": "Pay", "পরিশোধিত": "Paid", "পরিশোধিত:": "Paid:",
  "পাসওয়ার্ড": "Password", "পাসওয়ার্ড অন্তত ৮ অক্ষরের দিন": "Password must be at least 8 characters", "পুরুষ": "Male", "পেমেন্ট": "Payment",
  "প্যারামিটার": "Parameter", "প্রকাশিত রিপোর্ট দেখান": "Show released reports", "প্রদান": "Payments out", "প্রাপ্তি": "Receipts",
  "প্রারম্ভিক": "Opening", "প্রিন্ট": "Print", "প্ল্যাটফর্ম": "Platform", "ফলাফল": "Result", "ফ্ল্যাগ": "Flag", "বকেয়া": "Due", "বকেয়া:": "Due:",
  "বছর": "Years", "বদলালে শুধু নতুন টোকেনে প্রযোজ্য হয়, পুরোনো এন্ট্রি অপরিবর্তিত থাকে।": "Changes apply only to new tokens; old entries stay unchanged.",
  "বন্ধ": "Close", "বয়স": "Age", "বাংলা নাম": "Bangla name", "বাদ দিন": "Remove", "বিবরণ": "Description", "বিলিংয়ের সময়": "At billing",
  "বিশেষত্ব": "Specialty", "ব্যয়": "Expense", "ভাউচার নং": "Voucher no.",
  "ভুল এন্ট্রি মোছা যায় না (হিসাবের ইতিহাস অক্ষত রাখতে)। সংশোধনের জন্য উল্টো এন্ট্রি যোগ করুন।": "Wrong entries cannot be deleted (to keep the accounting history intact). Add a reversing entry to correct one.",
  "ভেন্ডর": "Vendor", "মন্তব্য": "Remarks", "মন্তব্য:": "Remarks:", "মহিলা": "Female", "মাস": "Months", "মূল্য": "Price", "মেয়াদ": "Valid until",
  "মেয়াদ খালি রাখলে সীমাহীন। মেয়াদ পার হলে ল্যাবের ডাটা-প্রবেশ নিজে থেকে বন্ধ হয়।": "Leave blank for no expiry. After the date, the lab's data access stops automatically.",
  "মোবাইল": "Mobile", "মোবাইল:": "Mobile:", "যোগ": "Add", "রিকনসিলিয়েশন চালান": "Run reconciliation", "রিপোর্ট প্রকাশের সময়": "At report release",
  "রিপোর্ট প্রিন্ট": "Print report", "রেফারার ডাক্তার (নেই)": "Referring doctor (none)", "রেফারার:": "Referrer:", "রেফারেন্স": "Reference",
  "রোগী": "Patient", "রোগী:": "Patient:", "রোগীর নাম ও অন্তত একটি টেস্ট দিন": "Enter the patient name and at least one test",
  "লগআউট": "Log out", "লগইন": "Log in", "লোগো:": "Logo:", "লোড হচ্ছে…": "Loading…", "ল্যাব": "Lab", "ল্যাব কাজ": "Lab work",
  "ল্যাবরেটরি রিপোর্ট:": "Laboratory report:", "ল্যাবের নাম": "Lab name", "শতাংশ": "Percent", "সংরক্ষণ": "Save", "সমাপনী": "Closing",
  "সমাপনী = প্রারম্ভিক + প্রাপ্তি − প্রদান। বিল করা কিন্তু অনাদায়ী টাকা এখানে আসে না।": "Closing = Opening + Receipts − Payments. Billed but uncollected money does not appear here.",
  "সরান": "Remove",
  "সাবস্ক্রিপশনের মেয়াদ শেষ হয়েছে। নবায়নের জন্য সরবরাহকারীর সাথে যোগাযোগ করুন।": "Your subscription has expired. Contact the provider to renew.",
  "সীমার বাইরের মান শুধু পর্যালোচনার সংকেত, রোগনির্ণয় নয়। একক ও সীমা যোগ্য কর্মীকে যাচাই করে লিখতে হবে।": "Out-of-range values are only a review flag, not a diagnosis. Units and ranges must be entered after verification by qualified staff.",
  "সেটিংস": "Settings", "কাগজ:": "Paper:", "অনুমতি লোড হয়নি। লগআউট করে আবার লগইন করুন। সমস্যা থাকলে এই বার্তার স্ক্রিনশট পাঠান:": "Permissions did not load. Log out and log in again. If the problem continues, send a screenshot of this message:", "আবার চেষ্টা করুন": "Try again", "কর্মী তালিকা আনা যায়নি। ডাটাবেসে 007_staff.sql চালানো হয়েছে কি না দেখুন।": "Could not load the staff list. Check that 007_staff.sql has been run in the database.", "কর্মী": "Staff", "(আপনি)": "(you)", ": অনুমতি (": ": Permissions (", "অনুমতি": "Permissions", "অনুমতি সংরক্ষিত হয়েছে।": "Permissions saved.", "আমন্ত্রণ পাঠান": "Send invitation", "আমন্ত্রণ পাঠানো হয়েছে। কর্মী এই ইমেইল দিয়ে সাইটে নিবন্ধন করলেই যুক্ত হবেন।": "Invitation sent. The staff member joins as soon as they register on the site with this email.", "আমন্ত্রণ বাতিল": "Cancel invitation", "আমন্ত্রণ বাতিল করবেন?": "Cancel this invitation?", "আমন্ত্রণ বাতিল হয়েছে।": "Invitation cancelled.", "আমন্ত্রিত (এখনো নিবন্ধন করেননি)": "Invited (not registered yet)", "আয়-ব্যয় এন্ট্রি": "Income & expense entries", "আয়-ব্যয় ও ক্যাশবুক দেখা": "View income, expenses and cashbook", "এই কর্মীকে বন্ধ করবেন? তিনি আর ঢুকতে পারবেন না।": "Switch this staff member off? They will no longer be able to log in.", "কমিশন দেখা": "View commission", "কর্মী আবার চালু হয়েছেন।": "Staff member is active again.", "কর্মী নিজে এই ইমেইল দিয়ে সাইটে নিবন্ধন (ইমেইল যাচাইসহ) করলেই আপনার ল্যাবে যুক্ত হবেন। ভূমিকা বাছলে ওই ভূমিকার ডিফল্ট অনুমতি বসে, পরে আপনি কমবেশি করতে পারবেন।": "The staff member joins your lab as soon as they register on the site with this email (with email verification). Choosing a role sets that role's default permissions, which you can adjust later.", "কর্মী হলে: অ্যাডমিন যে ইমেইলে আমন্ত্রণ দিয়েছেন সেই ইমেইল দিয়ে নিবন্ধন করুন।": "If you are staff: register with the email your admin invited.", "কর্মীকে বন্ধ করা হয়েছে, তিনি আর ঢুকতে পারবেন না।": "Staff member switched off; they can no longer log in.", "কর্মীর নাম": "Staff name", "কাস্টম": "Custom", "ক্যাটালগ বদলানো (টেস্ট, ডাক্তার)": "Change catalog (tests, doctors)", "টোকেন ও রোগী": "Tokens & patients", "নতুন কর্মী যোগ করুন": "Add new staff", "নতুন টোকেন তৈরি": "Create new token", "নমুনা সংগ্রহ ও প্রসেসিং": "Sample collection & processing", "নাম ও সঠিক ইমেইল দিন": "Enter a name and a valid email", "পেমেন্ট ও বকেয়া নেওয়া": "Take payments and dues", "প্রকাশিত রিপোর্ট সংশোধন": "Amend released reports", "ফলাফল দেখা": "View results", "ফলাফল যাচাই": "Verify results", "ফলাফল লেখা": "Enter results", "বন্ধ করুন": "Switch off", "ব্যবস্থাপনা (সাবধানে দিন)": "Management (grant with care)", "ভূমিকা": "Role", "ভূমিকার ডিফল্ট": "Role default", "ভূমিকার ডিফল্টে ফিরুন": "Reset to role default", "ভেরিফায়ার": "Verifier", "রিপোর্ট অনুমোদন": "Authorize reports", "রিফান্ড দেওয়া": "Give refunds", "রিসেপশনিস্ট": "Receptionist", "রোগী নিবন্ধন ও সম্পাদনা": "Register and edit patients", "রোগীর তথ্য দেখা": "View patient information", "ল্যাব টেকনিশিয়ান": "Lab technician", "সক্রিয়": "Active", "সেটিংস বদলানো": "Change settings", "স্বাক্ষরকারী": "Authorized signatory", "হিসাবরক্ষক": "Accountant", "⚠ এই অনুমতি পেলে ব্যক্তিটি টেস্ট, মূল্য, ডাক্তার বা ল্যাবের তথ্য বদলাতে পারবেন।": "⚠ With this permission the person can change tests, prices, doctors or lab details.", "⚠ রিপোর্ট অনুমোদন ও প্রকাশের অনুমতি শুধু যোগ্য ল্যাব কর্মীকেই দিন।": "⚠ Only give report authorization and release to qualified lab staff.", "ডিফল্ট টেস্টের তালিকা যোগ করুন": "Add default test list", "সাধারণ টেস্ট ও তাদের নমুনা মূল্য একসাথে যোগ হবে। যে টেস্ট আগে থেকে আছে তা বাদ যাবে। পরে মূল্য বদলাতে পারবেন।": "Common tests with sample prices will be added together. Tests that already exist are skipped. You can change the prices later.", "টেস্ট": "Test", "বাদ": "Removed", "আবার চালু করুন": "Reactivate", "সঠিক মূল্য দিন": "Enter a valid price", "এই টেস্ট বাদ দিলে নতুন টোকেনে আর আসবে না। আগের টোকেন ও রিপোর্ট অপরিবর্তিত থাকবে। বাদ দেবেন?": "If you remove this test it will no longer appear on new tokens. Earlier tokens and reports stay unchanged. Remove it?", "এই ডাক্তার বাদ দিলে নতুন টোকেনের তালিকায় আর আসবে না। আগের হিসাব ও বকেয়া কমিশন থাকবে। বাদ দেবেন?": "If you remove this doctor they will no longer appear on new tokens. Earlier records and outstanding commission stay. Remove them?", 'মূল্য বদলালে শুধু নতুন টোকেনে প্রযোজ্য হয়, আগের টোকেনের মূল্য অপরিবর্তিত থাকে। "বাদ দিন" মানে তালিকা থেকে সরানো; আগের হিসাব ও রিপোর্ট ঠিক রাখতে একেবারে মোছা হয় না।': 'A price change applies only to new tokens; earlier tokens keep their price. "Remove" means taking it off the list; it is not deleted outright, so earlier records and reports stay correct.', "দিনের হিসাব": "Daily summary", "আজ": "Today", "আজকের মোট টোকেন": "Total tokens today", "ওই দিনের মোট টোকেন": "Total tokens that day", "মোট বিল (নিট)": "Total billing (net)", "আদায় (রোগীর পেমেন্ট)": "Collections (patient payments)", "মোট আয়": "Total income", "কমিশন পরিশোধ": "Commission paid", "রিফান্ড": "Refunds", "মোট ব্যয়": "Total expenses", "দিনের নিট (আয় − ব্যয়)": "Day net (income − expenses)", "এটি আদায়ভিত্তিক হিসাব। বিল করা কিন্তু অনাদায়ী টাকা এখানে ধরা নেই।": "This is a cash-basis summary. Billed but uncollected money is not included.", "টেস্ট খুঁজুন বা তালিকা থেকে বাছুন": "Search or pick a test", "কোনো টেস্ট পাওয়া যায়নি": "No tests found", "লেখা:": "Text:", "স্বাভাবিক": "Normal", "বড়": "Large", "আরও বড়": "Larger", "৫৮ মিমি": "58 mm", "৮০ মিমি": "80 mm", "স্থগিত": "Suspended", "স্বাক্ষর: ____________": "Signature: ____________",
  'আগে "ক্যাটালগ" ট্যাবে টেস্ট যোগ করুন।': 'First add tests in the "Catalog" tab.',
  'অর্জন ও পরিশোধ আলাদা এন্ট্রি। পরিশোধ ক্যাশবুকে "প্রদান" হিসেবে যায়, ব্যয় হিসেবে নয়। বকেয়ার বেশি পরিশোধ করা যায় না। প্রতিটি এন্ট্রিতে তৈরির সময়ের হার সংরক্ষিত।':
    'Accrual and payment are separate entries. A payment goes to the cashbook as "Payments out", not as an expense. You cannot pay more than is outstanding. Each entry keeps the rate in force when it was created.',
  'কমিশন কার্যকর হয় শুধু সেটিংসে "কমিশন চালু" করলে। রিপোর্ট টেমপ্লেট এখনো Supabase Table Editor থেকে (report_templates) যোগ করতে হবে।':
    'Commission applies only when "Enable commission" is on in Settings. Report templates must still be added from the Supabase Table Editor (report_templates).',
};
const RX: [RegExp, string][] = [[/^(\d+)টি অমিল পাওয়া গেছে$/, "$1 discrepancies found"], [/^(\d+)টি টেস্ট নির্বাচিত$/, "$1 tests selected"], [/^(\d+)টি নতুন টেস্ট যোগ হয়েছে$/, "$1 new tests added"]];
export let lang = "bn";
const tx = (s: string): string | null => {
  const t = s.trim(); if (!t) return null;
  if (EN[t]) return EN[t];
  for (const [r, o] of RX) if (r.test(t)) return t.replace(r, o);
  return null;
};
const rec = new WeakMap<Node, { bn: string; en: string }>();

function apply(l: string) {
  const w = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
  let n: Node | null;
  while ((n = w.nextNode())) {
    const v = n.nodeValue || "", r = rec.get(n);
    if (l === "en") { const e = tx(v); if (e !== null) { const out = v.replace(v.trim(), () => e); rec.set(n, { bn: v, en: out }); n.nodeValue = out; } }
    else if (r && v === r.en) { n.nodeValue = r.bn; rec.delete(n); }
  }
  document.querySelectorAll<HTMLElement>("[placeholder]").forEach((el) => {
    const p = el.getAttribute("placeholder") || "", bn = el.dataset.bn;
    if (l === "en") { const e = tx(p); if (e !== null) { el.dataset.bn = p; el.setAttribute("placeholder", e); } }
    else if (bn !== undefined && p === tx(bn)) { el.setAttribute("placeholder", bn); delete el.dataset.bn; }
  });
}

export function LangBtn() {
  const [l, setL] = useState<string>(() => { try { return localStorage.getItem("lang") || "bn"; } catch { return "bn"; } });
  useEffect(() => {
    lang = l; try { localStorage.setItem("lang", l); } catch {}
    const opts = { childList: true, subtree: true, characterData: true, attributes: true, attributeFilter: ["placeholder"] };
    let raf = 0;
    const mo = new MutationObserver(() => run());
    const run = () => { cancelAnimationFrame(raf); raf = requestAnimationFrame(() => { mo.disconnect(); apply(l); mo.observe(document.body, opts); }); };
    run();
    return () => { cancelAnimationFrame(raf); mo.disconnect(); };
  }, [l]);
  useEffect(() => { const a = window.alert.bind(window), c = window.confirm.bind(window); window.alert = (m: any) => a(lang === "en" ? (tx(String(m)) ?? m) : m); window.confirm = (m?: string) => c(lang === "en" ? (tx(String(m)) ?? m) : m); return () => { window.alert = a; window.confirm = c; }; }, []);
  return <button className="noprint fixed bottom-3 right-3 z-[60] bg-slate-800 text-white rounded-full px-4 py-2 shadow" onClick={() => setL(l === "en" ? "bn" : "en")}>{l === "en" ? "বাংলা" : "English"}</button>;
}

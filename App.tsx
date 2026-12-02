import { Fragment, createContext, useContext, useEffect, useRef, useState } from "react";
import { createClient } from "@supabase/supabase-js";

const sb = createClient(import.meta.env.VITE_SUPABASE_URL, import.meta.env.VITE_SUPABASE_ANON_KEY);
const L = (n: number) => "৳" + Math.round(n).toLocaleString("en-IN");
const key = () => crypto.randomUUID();
const today = () => new Date().toLocaleDateString("en-CA", { timeZone: "Asia/Dhaka" });
const one = (x: any) => (Array.isArray(x) ? x[0] : x);
const I = "border border-slate-300 rounded px-2 py-1";
const B = "bg-teal-700 text-white rounded px-3 py-1 disabled:opacity-50";
const B2 = "border border-slate-300 rounded px-3 py-1";
const ST = ["Pending", "Sample Collected", "Processing", "Result Entered", "Verified", "Authorized", "Released"];
const NEED: any = { "Sample Collected": "sample.handle", Processing: "sample.handle", "Result Entered": "result.enter",
  Verified: "result.verify", Authorized: "result.authorize", Released: "result.release" };
const flag = (r: any) => { const v = parseFloat(r.v), lo = parseFloat(r.lo), hi = parseFloat(r.hi); return v < lo ? "নিচে" : v > hi ? "উপরে" : ""; };

const PaperCtx = createContext<string>("A4");
// paper presets: n=name size, a=address size, l=logo height, f=base font, w=content width, pg=@page size
const FsCtx = createContext<number>(1);
const PS: any = { "58": { n: 20, a: 12, l: 48, f: 14, w: "48mm", pg: "58mm auto" }, "80": { n: 24, a: 14, l: 60, f: 15, w: "72mm", pg: "80mm auto" }, A4: { n: 28, a: 15, l: 80, f: 14, w: "720px", pg: "A4" } };

function Head({ lab }: any) {   // centered header: big name, smaller address and mobile; scales with paper size
  const p = PS[useContext(PaperCtx)] || PS.A4, sc = useContext(FsCtx);
  return (
    <div className="text-center border-b-2 border-black pb-2 mb-3">
      {lab?.logo && <img src={lab.logo} className="mx-auto object-contain" style={{ maxHeight: p.l * sc, maxWidth: "90%" }} />}
      <div className="font-bold leading-tight" style={{ fontSize: p.n * sc }}>{lab?.name}</div>
      {lab?.address && <div style={{ fontSize: p.a * sc }}>{lab.address}</div>}
      {lab?.phone && <div style={{ fontSize: p.a * sc }}>মোবাইল: {lab.phone}</div>}
    </div>);
}

function Login() {
  const [e, setE] = useState(""), [p, setP] = useState(""), [reg, setReg] = useState(false), [msg, setMsg] = useState("");
  const go = async () => {
    if (reg) {
      if (p.length < 8) return alert("পাসওয়ার্ড অন্তত ৮ অক্ষরের দিন");
      const { data, error } = await sb.auth.signUp({ email: e, password: p });
      if (error) return alert(error.message);
      if (!data.session) setMsg("আপনার ইমেইলে একটি যাচাই লিংক পাঠানো হয়েছে। লিংকে চাপ দিয়ে এসে লগইন করুন।");
    } else { const { error } = await sb.auth.signInWithPassword({ email: e, password: p }); if (error) alert(error.message); }
  };
  return (
    <div className="max-w-sm mx-auto mt-20 p-4 space-y-3">
      <h1 className="text-2xl font-bold">Smart Lab Manager</h1>
      <h2 className="text-lg">{reg ? "নতুন দোকান নিবন্ধন" : "লগইন"}</h2>
      {reg && <p className="text-sm text-slate-500">কর্মী হলে: অ্যাডমিন যে ইমেইলে আমন্ত্রণ দিয়েছেন সেই ইমেইল দিয়ে নিবন্ধন করুন।</p>}
      <input className={I + " w-full"} placeholder="ইমেইল" value={e} onChange={(x) => setE(x.target.value)} />
      <input className={I + " w-full"} type="password" placeholder="পাসওয়ার্ড" value={p} onChange={(x) => setP(x.target.value)} />
      <button className={B + " w-full"} onClick={go}>{reg ? "নিবন্ধন করুন" : "লগইন"}</button>
      {msg && <p className="text-teal-700">{msg}</p>}
      <button className="underline text-sm" onClick={() => { setReg(!reg); setMsg(""); }}>{reg ? "আগে থেকে অ্যাকাউন্ট আছে? লগইন" : "নতুন দোকান? নিবন্ধন করুন"}</button>
    </div>);
}

function CreateLab({ done }: any) {
  const [n, setN] = useState(""), [m, setM] = useState("");
  const go = async () => { const { error } = await sb.rpc("create_lab", { p_lab_name: n, p_full_name: m }); if (error) alert(error.message); else done(); };
  return (
    <div className="max-w-sm mx-auto mt-20 p-4 space-y-3">
      <h2 className="text-xl font-bold">নতুন ল্যাব তৈরি</h2>
      <input className={I + " w-full"} placeholder="ল্যাবের নাম" value={n} onChange={(x) => setN(x.target.value)} />
      <input className={I + " w-full"} placeholder="আপনার নাম" value={m} onChange={(x) => setM(x.target.value)} />
      <button className={B} onClick={go}>তৈরি করুন</button>
    </div>);
}

function Receipt({ id, lab }: any) {
  const [t, setT] = useState<any>(null);
  useEffect(() => { (async () => {
    const { data } = await sb.from("tokens").select("token_no,token_date,created_at,patients(full_name,age_value,age_unit,gender),doctors(full_name),token_items(price_snapshot,tests(name_bn,name_en)),bills(id,gross_amount,discount_amount,net_amount)").eq("id", id).single();
    const b = one(data.bills); const { data: p } = await sb.from("payments").select("amount").eq("bill_id", b.id);
    setT({ ...data, b, paid: (p || []).reduce((s: number, x: any) => s + +x.amount, 0) });
  })(); }, [id]);
  if (!t) return <p>লোড হচ্ছে…</p>;
  const pt = one(t.patients);
  return (
    <div>
      <Head lab={lab} />
      <h3 className="text-lg font-bold text-center mb-1">টোকেন রসিদ</h3><div className="text-center font-bold mb-1" style={{ fontSize: "2em" }}>{t.token_no}</div>
      <p>টোকেন: <b>{t.token_no}</b> | তারিখ: {t.token_date}<br />রোগী: {pt.full_name}, {pt.age_value} {pt.age_unit}, {pt.gender}<br />রেফারার: {one(t.doctors)?.full_name || "—"}</p>
      <table className="w-full my-2">{t.token_items.map((i: any, k: number) => <tr key={k} className="border-b"><td>{one(i.tests).name_bn} / {one(i.tests).name_en}</td><td className="text-right">{L(i.price_snapshot)}</td></tr>)}</table>
      <p>Gross: {L(t.b.gross_amount)}<br />ডিসকাউন্ট: {L(t.b.discount_amount)}<br />নিট: <b>{L(t.b.net_amount)}</b><br />পরিশোধিত: {L(t.paid)}<br />বকেয়া: <b>{L(t.b.net_amount - t.paid)}</b></p>
    </div>);
}

function Report({ it, lab }: any) {
  const paper = useContext(PaperCtx), r = one(it.test_results), tk = one(it.tokens), pt = one(tk.patients), rows = r?.result_values || [];
  return (
    <div>
      <Head lab={lab} />
      <h3 className="text-lg font-bold text-center mb-2">ল্যাবরেটরি রিপোর্ট: {one(it.tests).name_en}</h3>
      <p>টোকেন: {tk.token_no} | রোগী: {pt.full_name}, {pt.age_value} {pt.age_unit}, {pt.gender}</p>
      {paper === "A4" ? (<table className="w-full my-2"><thead><tr className="border-b text-left"><th>প্যারামিটার</th><th>ফলাফল</th><th>একক</th><th>রেফারেন্স</th><th>ফ্ল্যাগ</th></tr></thead>
        <tbody>{rows.map((x: any, k: number) => <tr key={k} className="border-b"><td>{x.n}</td><td>{x.v}</td><td>{x.u}</td><td>{x.lo} – {x.hi}</td><td>{flag(x)}</td></tr>)}</tbody></table>) : (<div className="my-2">{rows.map((x: any, k: number) => <div key={k} className="border-b py-1"><b>{x.n}</b>: {x.v} {x.u}<br /><span className="opacity-70">({x.lo} – {x.hi}) {flag(x)}</span></div>)}</div>)}
      {r?.remarks && <p>মন্তব্য: {r.remarks}</p>}
      <p className="mt-6">অনুমোদনকারী: {r?.signatory_name}<br /><br />স্বাক্ষর: ____________</p>
    </div>);
}

function Tok({ show }: any) {
  const [tests, setTests] = useState<any[]>([]), [docs, setDocs] = useState<any[]>([]), [acc, setAcc] = useState<any[]>([]);
  const [f, setF] = useState<any>({ unit: "year", gender: "male", disc: "", pay: "", acc: "", doc: "" });
  const [sel, setSel] = useState<Record<string, boolean>>({}), [q, setQ] = useState(""), [found, setFound] = useState<any[]>([]), [pid, setPid] = useState<any>(null);
  const idem = useRef(key()), [busy, setBusy] = useState(false); const [tq, setTq] = useState(""), [dd, setDd] = useState(false);
  useEffect(() => { (async () => {
    setTests((await sb.from("tests").select("*").eq("is_active", true).order("name_en")).data || []);
    setDocs((await sb.from("doctors").select("*").eq("is_active", true).order("full_name")).data || []);
    setAcc((await sb.from("financial_accounts").select("*").order("name")).data || []);
  })(); }, []);
  useEffect(() => { const c = q.replace(/[,()%]/g, ""); if (c.length < 2) { setFound([]); return; }
    sb.from("patients").select("*").or(`full_name.ilike.%${c}%,mobile.ilike.%${c}%,patient_code.ilike.%${c}%`).limit(5).then((r) => setFound(r.data || [])); }, [q]);
  const ids = Object.keys(sel).filter((k) => sel[k]);
  const gross = ids.reduce((s, k) => s + +tests.find((t) => t.id === k).standard_price, 0), net = gross - (+f.disc || 0);
  const tn = (t: any) => (t.name_bn && t.name_bn !== t.name_en ? `${t.name_bn} / ${t.name_en}` : t.name_en);
  const shown = tests.filter((t) => { const q = tq.trim().toLowerCase(); return !q || [t.name_bn, t.name_en, t.test_code].some((x) => (x || "").toLowerCase().includes(q)); }).slice(0, 60);
  const set = (k: string) => (e: any) => setF({ ...f, [k]: e.target.value });
  const go = async () => {
    if (!ids.length || (!pid && !f.name)) return alert("রোগীর নাম ও অন্তত একটি টেস্ট দিন");
    setBusy(true); const a = acc.find((x) => x.id === f.acc);
    const { data, error } = await sb.rpc("create_token", { p_idem: idem.current, p_test_ids: ids, p_patient_id: pid?.id ?? null,
      p_new_patient: pid ? null : { full_name: f.name, age_value: +f.age || 0, age_unit: f.unit, gender: f.gender, mobile: f.mobile || null, address: f.address || null },
      p_doctor_id: f.doc || null, p_discount: +f.disc || 0, p_pay_account: f.acc || null, p_pay_method: a?.name ?? null, p_pay_amount: +f.pay || 0, p_pay_ref: null });
    setBusy(false); if (error) return alert(error.message);
    idem.current = key(); setSel({}); setTq(""); setF({ ...f, name: "", age: "", mobile: "", address: "", disc: "", pay: "" }); setPid(null); setQ(""); show(<Receipt id={data} lab={null} />, data);
  };
  return (
    <div className="space-y-3">
      <div className="border rounded p-3 space-y-2"><b>রোগী</b>
        <input className={I + " w-full"} placeholder="আগের রোগী খুঁজুন (নাম / মোবাইল / ID)" value={q} onChange={(e) => setQ(e.target.value)} />
        {found.map((p) => <button key={p.id} className={B2 + " mr-2"} onClick={() => { setPid(p); setQ(""); }}>{p.full_name} · {p.mobile} · {p.patient_code}</button>)}
        {pid ? <p>নির্বাচিত: <b>{pid.full_name}</b> ({pid.patient_code}) <button className="underline" onClick={() => setPid(null)}>বাদ দিন</button></p> :
          <div className="flex flex-wrap gap-2"><input className={I} placeholder="নাম" value={f.name || ""} onChange={set("name")} />
            <input className={I + " w-20"} type="number" placeholder="বয়স" value={f.age || ""} onChange={set("age")} />
            <select className={I} value={f.unit} onChange={set("unit")}><option value="year">বছর</option><option value="month">মাস</option><option value="day">দিন</option></select>
            <select className={I} value={f.gender} onChange={set("gender")}><option value="male">পুরুষ</option><option value="female">মহিলা</option><option value="other">অন্যান্য</option></select>
            <input className={I} placeholder="মোবাইল" value={f.mobile || ""} onChange={set("mobile")} /><input className={I} placeholder="ঠিকানা" value={f.address || ""} onChange={set("address")} /></div>}
        <select className={I} value={f.doc} onChange={set("doc")}><option value="">রেফারার ডাক্তার (নেই)</option>{docs.map((d) => <option key={d.id} value={d.id}>{d.full_name}</option>)}</select>
      </div>
      <div className="border rounded p-3 space-y-2"><b>টেস্ট (একটি টোকেনে একাধিক)</b>
        <div className="relative">
          <input className={I + " w-full"} placeholder="টেস্ট খুঁজুন বা তালিকা থেকে বাছুন" value={tq} onChange={(e) => { setTq(e.target.value); setDd(true); }} onFocus={() => setDd(true)} onBlur={() => setTimeout(() => setDd(false), 150)}
            onKeyDown={(e) => { if (e.key === "Enter") { e.preventDefault(); const f = shown.find((t) => !sel[t.id]); if (f) setSel({ ...sel, [f.id]: true }); setTq(""); } }} />
          {dd && <div className="absolute z-20 left-0 right-0 mt-1 max-h-72 overflow-auto bg-white text-black border rounded shadow">
            {shown.map((t) => <button key={t.id} type="button" className="block w-full text-left px-3 py-2 hover:bg-slate-100 border-b" onMouseDown={(e) => { e.preventDefault(); setSel({ ...sel, [t.id]: !sel[t.id] }); }}>
              {sel[t.id] ? "✓ " : ""}{tn(t)} — {L(t.standard_price)}</button>)}
            {!shown.length && <div className="p-3 text-slate-500">কোনো টেস্ট পাওয়া যায়নি</div>}</div>}
        </div>
        <div className="flex flex-wrap gap-2">{ids.map((k) => { const t = tests.find((x) => x.id === k); return <span key={k} className="inline-flex items-center gap-2 border rounded-full px-3 py-1 bg-teal-50 text-black">{tn(t)} · {L(t.standard_price)}
          <button type="button" className="font-bold" onClick={() => setSel({ ...sel, [k]: false })}>×</button></span>; })}</div>
        {ids.length > 0 && <p className="text-sm text-slate-500">{`${ids.length}টি টেস্ট নির্বাচিত`}</p>}
        {!tests.length && <p className="text-slate-500">আগে "ক্যাটালগ" ট্যাবে টেস্ট যোগ করুন।</p>}</div>
      <div className="flex flex-wrap gap-2 items-center">Gross: <b>{L(gross)}</b>
        <input className={I + " w-28"} type="number" placeholder="ডিসকাউন্ট" value={f.disc} onChange={set("disc")} />Net: <b>{L(net)}</b>
        <input className={I + " w-28"} type="number" placeholder="এখন পেমেন্ট" value={f.pay} onChange={set("pay")} />
        <select className={I} value={f.acc} onChange={set("acc")}><option value="">অ্যাকাউন্ট</option>{acc.map((a) => <option key={a.id} value={a.id}>{a.name}</option>)}</select>
        <button className={B} disabled={busy} onClick={go}>টোকেন তৈরি</button></div>
    </div>);
}

function Dues({ show }: any) {
  const [rows, setRows] = useState<any[]>([]), [acc, setAcc] = useState<any[]>([]), [v, setV] = useState<any>({}), keys = useRef<any>({});
  const load = async () => { setRows((await sb.from("patient_dues").select("*").order("token_date", { ascending: false })).data || []);
    setAcc((await sb.from("financial_accounts").select("*").order("name")).data || []); };
  useEffect(() => { load(); }, []);
  const pay = async (r: any) => { const x = v[r.bill_id] || {}, a = acc.find((z) => z.id === x.acc);
    if (!a || !(+x.amt > 0)) return alert("পরিমাণ ও অ্যাকাউন্ট দিন");
    keys.current[r.bill_id] ||= key();
    const { error } = await sb.rpc("record_payment", { p_bill: r.bill_id, p_account: a.id, p_method: a.name, p_amount: +x.amt, p_ref: null, p_idem: keys.current[r.bill_id] });
    if (error) return alert(error.message); delete keys.current[r.bill_id]; setV({ ...v, [r.bill_id]: {} }); load(); };
  return (
    <table className="w-full text-sm"><thead><tr className="text-left border-b"><th>টোকেন</th><th>রোগী</th><th>নিট</th><th>বকেয়া</th><th>পেমেন্ট</th></tr></thead>
      <tbody>{rows.map((r) => <tr key={r.bill_id} className="border-b"><td>{r.token_no}</td><td>{r.full_name}</td><td>{L(r.net_amount)}</td><td className="text-red-600">{L(r.due)}</td>
        <td className="flex gap-1 py-1"><input className={I + " w-24"} type="number" value={v[r.bill_id]?.amt || ""} onChange={(e) => setV({ ...v, [r.bill_id]: { ...v[r.bill_id], amt: e.target.value } })} />
          <select className={I} value={v[r.bill_id]?.acc || ""} onChange={(e) => setV({ ...v, [r.bill_id]: { ...v[r.bill_id], acc: e.target.value } })}><option value="">অ্যাকাউন্ট</option>{acc.map((a) => <option key={a.id} value={a.id}>{a.name}</option>)}</select>
          <button className={B} onClick={() => pay(r)}>যোগ</button></td></tr>)}</tbody></table>);
}

function Lab({ can, show, lab }: any) {
  const [items, setItems] = useState<any[]>([]), [rel, setRel] = useState(false), [open, setOpen] = useState<any>(null), [rows, setRows] = useState<any[]>([]), [rem, setRem] = useState("");
  const load = async () => { let q = sb.from("token_items").select("id,workflow_status,tests(name_bn,name_en,report_templates(params)),tokens(token_no,patients(full_name,age_value,age_unit,gender)),test_results(result_values,remarks,signatory_name)").order("id", { ascending: false }).limit(60);
    q = rel ? q.eq("workflow_status", "Released") : q.neq("workflow_status", "Released"); setItems((await q).data || []); };
  useEffect(() => { load(); setOpen(null); }, [rel]);
  const edit = (it: any) => { const r = one(it.test_results), p = one(one(it.tests).report_templates)?.params || [];
    setRows(r?.result_values?.length ? r.result_values : p.length ? p.map((x: any) => ({ ...x, v: "" })) : [{ n: one(it.tests).name_en, v: "", u: "", lo: "", hi: "" }]); setRem(r?.remarks || ""); setOpen(it.id); };
  const save = async (it: any) => { const { error } = await sb.rpc("save_result", { p_item: it.id, p_values: rows, p_remarks: rem || null }); if (error) alert(error.message); else load(); };
  const adv = async (it: any, to: string) => { const { error } = await sb.rpc("advance_item", { p_item: it.id, p_to: to }); if (error) alert(error.message); else load(); };
  return (
    <div className="space-y-2"><label><input type="checkbox" checked={rel} onChange={(e) => setRel(e.target.checked)} /> প্রকাশিত রিপোর্ট দেখান</label>
      {items.map((it) => { const k = ST.indexOf(it.workflow_status), nx = ST[k + 1], pt = one(one(it.tokens).patients);
        return (<div key={it.id} className="border rounded p-2"><div className="flex flex-wrap gap-2 items-center justify-between">
          <span>{one(it.tokens).token_no} · {pt.full_name} · <b>{one(it.tests).name_en}</b> · {it.workflow_status}</span>
          <span className="flex gap-1">
            {k >= 1 && k <= 3 && can("result.enter") && <button className={B2} onClick={() => edit(it)}>ফলাফল</button>}
            {nx && can(NEED[nx]) && <button className={B} onClick={() => adv(it, nx)}>→ {nx}</button>}
            {k === 6 && <button className={B2} onClick={() => show(<Report it={it} lab={lab} />)}>রিপোর্ট প্রিন্ট</button>}</span></div>
          {open === it.id && <div className="mt-2 space-y-1">{rows.map((x, i) => <div key={i} className="flex flex-wrap gap-1 items-center"><span className="w-40">{x.n}</span>
            {(["v", "u", "lo", "hi"] as const).map((f) => <input key={f} className={I + " w-24"} placeholder={{ v: "ফলাফল", u: "একক", lo: "নিম্ন", hi: "উচ্চ" }[f]} value={x[f] || ""} onChange={(e) => setRows(rows.map((y, j) => j === i ? { ...y, [f]: e.target.value } : y))} />)}
            <span className="text-red-600">{flag(x)}</span></div>)}
            <input className={I + " w-full"} placeholder="মন্তব্য" value={rem} onChange={(e) => setRem(e.target.value)} />
            <p className="text-xs text-slate-500">সীমার বাইরের মান শুধু পর্যালোচনার সংকেত, রোগনির্ণয় নয়। একক ও সীমা যোগ্য কর্মীকে যাচাই করে লিখতে হবে।</p>
            <button className={B} onClick={() => save(it)}>সংরক্ষণ</button></div>}</div>); })}</div>);
}

function Pending({ st }: any) {
  const m: any = { pending: "আপনার নিবন্ধন অনুমোদনের অপেক্ষায় আছে। অনুমোদন হলে এখানে এসে আবার লগইন করুন।",
    suspended: "এই ল্যাবের অ্যাকাউন্ট স্থগিত আছে। সহায়তার জন্য সরবরাহকারীর সাথে যোগাযোগ করুন।",
    expired: "সাবস্ক্রিপশনের মেয়াদ শেষ হয়েছে। নবায়নের জন্য সরবরাহকারীর সাথে যোগাযোগ করুন।" };
  return (
    <div className="max-w-md mx-auto mt-20 p-4 space-y-3"><h2 className="text-xl font-bold">{st.lab_name}</h2><p>{m[st.status] || st.status}</p>
      <button className={B2} onClick={() => sb.auth.signOut()}>লগআউট</button></div>);
}

function Platform() {
  const [r, setR] = useState<any[]>([]), [d, setD] = useState<any>({});
  const load = async () => setR((await sb.rpc("platform_labs")).data || []);
  useEffect(() => { load(); }, []);
  const set = async (id: string, status: string) => { const { error } = await sb.rpc("platform_set_lab", { p_lab: id, p_status: status, p_valid_until: d[id] || null }); if (error) alert(error.message); else load(); };
  const nm: any = { pending: "অপেক্ষায়", active: "চালু", suspended: "স্থগিত" };
  return (
    <div className="overflow-x-auto"><table className="w-full text-sm"><thead><tr className="text-left border-b"><th>ল্যাব</th><th>অ্যাডমিন</th><th>অবস্থা</th><th>মেয়াদ</th><th></th></tr></thead>
      <tbody>{r.map((x) => <tr key={x.id} className="border-b"><td><b>{x.name}</b><br />{x.address} {x.phone}</td><td>{x.admin_name}<br />{x.admin_email}</td>
        <td className={x.status === "pending" ? "text-amber-600" : ""}>{nm[x.status]}</td>
        <td><input className={I} type="date" value={d[x.id] ?? x.valid_until ?? ""} onChange={(e) => setD({ ...d, [x.id]: e.target.value })} /></td>
        <td className="space-x-1"><button className={B} onClick={() => set(x.id, "active")}>অনুমোদন / চালু</button><button className={B2} onClick={() => set(x.id, "suspended")}>স্থগিত</button></td></tr>)}</tbody></table>
      <p className="text-xs text-slate-500 mt-2">মেয়াদ খালি রাখলে সীমাহীন। মেয়াদ পার হলে ল্যাবের ডাটা-প্রবেশ নিজে থেকে বন্ধ হয়।</p></div>);
}

function DayView() {   // daily summary: totals for any chosen date (default today)
  const [d, setD] = useState(today()), [x, setX] = useState<any>(null);
  useEffect(() => { (async () => {
    setX(null);
    const t = await sb.from("tokens").select("id", { count: "exact", head: true }).eq("token_date", d).eq("status", "active");
    const b = (await sb.from("bills").select("net_amount,tokens!inner(token_date)").eq("tokens.token_date", d)).data;
    const l = (await sb.from("ledger_entries").select("amount,source_type").eq("entry_date", d)).data || [];
    const sm = (k: string) => l.filter((r: any) => r.source_type === k).reduce((s: number, r: any) => s + +r.amount, 0);
    setX({ tok: t.error ? "—" : String(t.count ?? 0), net: (b || []).reduce((s: number, r: any) => s + +r.net_amount, 0), col: sm("payment"), inc: sm("income"), exp: sm("expense"), com: sm("commission_settlement"), ref: sm("refund") });
  })(); }, [d]);
  const c = (a: string, v: string, cls = "") => <div className="border rounded p-2"><div className="text-xs text-slate-500">{a}</div><div className={"text-lg font-bold " + cls}>{v}</div></div>;
  const isToday = d === today();
  return (
    <div className="border rounded p-3 space-y-2">
      <div className="flex flex-wrap gap-2 items-center"><b>দিনের হিসাব</b><input className={I} type="date" value={d} onChange={(e) => e.target.value && setD(e.target.value)} />
        <button className={isToday ? B : B2} onClick={() => setD(today())}>আজ</button></div>
      {!x ? <p>লোড হচ্ছে…</p> : <>
        <div className="grid grid-cols-2 md:grid-cols-5 gap-2">
          {c(isToday ? "আজকের মোট টোকেন" : "ওই দিনের মোট টোকেন", x.tok)}{c("মোট বিল (নিট)", L(x.net))}
          {c("আদায় (রোগীর পেমেন্ট)", L(x.col))}{c("অন্যান্য আয়", L(x.inc))}{c("মোট আয়", L(x.col + x.inc), "text-teal-700")}
          {c("ব্যয়", L(x.exp))}{c("কমিশন পরিশোধ", L(x.com))}{c("রিফান্ড", L(x.ref))}{c("মোট ব্যয়", L(x.exp + x.com + x.ref), "text-red-600")}
          {c("দিনের নিট (আয় − ব্যয়)", L(x.col + x.inc - x.exp - x.com - x.ref), x.col + x.inc - x.exp - x.com - x.ref < 0 ? "text-red-600" : "")}</div>
        <p className="text-xs text-slate-500">এটি আদায়ভিত্তিক হিসাব। বিল করা কিন্তু অনাদায়ী টাকা এখানে ধরা নেই।</p></>}
    </div>);
}

function Money({ lab }: any) {
  const [kind, setKind] = useState("expense"), [f, setF] = useState<any>({ date: today(), cat: "", desc: "", amt: "", acc: "", vendor: "", voucher: "" });
  const [cats, setCats] = useState<any[]>([]), [acc, setAcc] = useState<any[]>([]), [ex, setEx] = useState<any[]>([]), [inc, setInc] = useState<any[]>([]), [sum, setSum] = useState<any>({});
  const idem = useRef(key()), [busy, setBusy] = useState(false);
  const load = async () => {
    setCats((await sb.from("expense_categories").select("*").eq("is_active", true).order("name")).data || []);
    setAcc((await sb.from("financial_accounts").select("*").order("name")).data || []);
    setEx((await sb.from("expenses").select("expense_date,description,amount,vendor,voucher_no,expense_categories(name),financial_accounts(name)").order("expense_date", { ascending: false }).limit(30)).data || []);
    setInc((await sb.from("income_transactions").select("income_date,category,description,amount,financial_accounts(name)").order("income_date", { ascending: false }).limit(30)).data || []);
    const m = today().slice(0, 7) + "-01", sm = (a: any[], k: string) => (a || []).reduce((t, x) => t + +x[k], 0);
    const e = (await sb.from("expenses").select("amount").gte("expense_date", m)).data, i = (await sb.from("income_transactions").select("amount").gte("income_date", m)).data;
    const b = (await sb.from("bills").select("net_amount,tokens!inner(token_date)").gte("tokens.token_date", m)).data, c = (await sb.from("commission_entries").select("amount").gte("created_at", m)).data;
    setSum({ net: sm(b || [], "net_amount"), inc: sm(i || [], "amount"), exp: sm(e || [], "amount"), com: sm(c || [], "amount") });
  };
  useEffect(() => { load(); }, []);
  const set = (k: string) => (e: any) => setF({ ...f, [k]: e.target.value });
  const go = async () => {
    if (!(+f.amt > 0) || !f.acc || (!f.cat && kind === "expense")) return alert("ক্যাটাগরি, পরিমাণ ও অ্যাকাউন্ট দিন");
    setBusy(true);
    const { error } = kind === "expense"
      ? await sb.rpc("record_expense", { p_date: f.date, p_category: f.cat, p_desc: f.desc || null, p_amount: +f.amt, p_account: f.acc, p_vendor: f.vendor || null, p_voucher: f.voucher || null, p_attachment: null, p_idem: idem.current })
      : await sb.rpc("record_income", { p_date: f.date, p_category: f.cat || "অন্যান্য আয়", p_desc: f.desc || null, p_amount: +f.amt, p_account: f.acc, p_ref: f.voucher || null, p_idem: idem.current });
    setBusy(false); if (error) return alert(error.message);
    idem.current = key(); setF({ ...f, cat: "", desc: "", amt: "", vendor: "", voucher: "" }); load();
  };
  const k = (a: string, v: number, c = "") => <div className="border rounded p-2"><div className="text-xs text-slate-500">{a}</div><div className={"text-lg font-bold " + c}>{L(v)}</div></div>;
  return (
    <div className="space-y-3">
      <DayView />
      <div className="grid grid-cols-2 md:grid-cols-5 gap-2">{k("এই মাসের নিট বিলিং", sum.net || 0)}{k("অন্যান্য আয়", sum.inc || 0)}{k("পরিচালন ব্যয়", sum.exp || 0)}{k("কমিশন অর্জিত", sum.com || 0)}{k("আনুমানিক লাভ", (sum.net || 0) + (sum.inc || 0) - (sum.exp || 0) - (sum.com || 0))}</div>
      <p className="text-xs text-slate-500">আনুমানিক লাভ = নিট বিলিং + অন্যান্য আয় − পরিচালন ব্যয় − কমিশন অর্জিত। টেস্টের অভ্যন্তরীণ খরচ ধরা নেই। কমিশন পরিশোধ এখানে ব্যয় নয়, তাই দুবার গণনা হয় না।</p>
      <div className="border rounded p-3 space-y-2">
        <div className="flex gap-2"><button className={kind === "expense" ? B : B2} onClick={() => setKind("expense")}>ব্যয়</button><button className={kind === "income" ? B : B2} onClick={() => setKind("income")}>অন্যান্য আয়</button></div>
        <div className="flex flex-wrap gap-2"><input className={I} type="date" value={f.date} onChange={set("date")} />
          {kind === "expense" ? <select className={I} value={f.cat} onChange={set("cat")}><option value="">ক্যাটাগরি</option>{cats.map((c) => <option key={c.id} value={c.id}>{c.name}</option>)}</select>
            : <input className={I} placeholder="ক্যাটাগরি" value={f.cat} onChange={set("cat")} />}
          <input className={I} placeholder="বিবরণ" value={f.desc} onChange={set("desc")} /><input className={I + " w-28"} type="number" placeholder="পরিমাণ" value={f.amt} onChange={set("amt")} />
          <select className={I} value={f.acc} onChange={set("acc")}><option value="">অ্যাকাউন্ট</option>{acc.map((a) => <option key={a.id} value={a.id}>{a.name}</option>)}</select>
          {kind === "expense" && <input className={I} placeholder="ভেন্ডর" value={f.vendor} onChange={set("vendor")} />}
          <input className={I} placeholder={kind === "expense" ? "ভাউচার নং" : "রেফারেন্স"} value={f.voucher} onChange={set("voucher")} />
          <button className={B} disabled={busy} onClick={go}>সংরক্ষণ</button></div>
        <p className="text-xs text-slate-500">ভুল এন্ট্রি মোছা যায় না (হিসাবের ইতিহাস অক্ষত রাখতে)। সংশোধনের জন্য উল্টো এন্ট্রি যোগ করুন।</p></div>
      <table className="w-full text-sm"><thead><tr className="text-left border-b"><th>তারিখ</th><th>ধরন</th><th>বিবরণ</th><th>অ্যাকাউন্ট</th><th className="text-right">পরিমাণ</th></tr></thead>
        <tbody>{[...ex.map((x) => ({ d: x.expense_date, t: "ব্যয়", n: [one(x.expense_categories)?.name, x.description, x.vendor, x.voucher_no].filter(Boolean).join(" · "), a: one(x.financial_accounts)?.name, v: x.amount })),
          ...inc.map((x) => ({ d: x.income_date, t: "আয়", n: [x.category, x.description].filter(Boolean).join(" · "), a: one(x.financial_accounts)?.name, v: x.amount }))]
          .sort((a, b) => b.d.localeCompare(a.d)).map((x, i) => <tr key={i} className="border-b"><td>{x.d}</td><td>{x.t}</td><td>{x.n}</td><td>{x.a}</td><td className="text-right">{L(x.v)}</td></tr>)}</tbody></table>
    </div>);
}

function Commission({ lab }: any) {
  const [rows, setRows] = useState<any[]>([]), [docs, setDocs] = useState<any[]>([]), [acc, setAcc] = useState<any[]>([]), [v, setV] = useState<any>({}), [open, setOpen] = useState<any>(null), [ent, setEnt] = useState<any[]>([]);
  const keys = useRef<any>({});
  const load = async () => {
    setRows((await sb.from("doctor_commission_balance").select("*").order("full_name")).data || []);
    setDocs((await sb.from("doctors").select("*").order("full_name")).data || []);
    setAcc((await sb.from("financial_accounts").select("*").order("name")).data || []);
  };
  useEffect(() => { load(); }, []);
  const settle = async (r: any) => { const x = v[r.doctor_id] || {}; if (!(+x.amt > 0) || !x.acc) return alert("পরিমাণ ও অ্যাকাউন্ট দিন");
    keys.current[r.doctor_id] ||= key();
    const { error } = await sb.rpc("settle_commission", { p_doctor: r.doctor_id, p_account: x.acc, p_amount: +x.amt, p_idem: keys.current[r.doctor_id] });
    if (error) return alert(error.message); delete keys.current[r.doctor_id]; setV({ ...v, [r.doctor_id]: {} }); load(); };
  const entries = async (id: string) => { if (open === id) { setOpen(null); return; }
    setEnt((await sb.from("commission_entries").select("created_at,eligible_amount,rate_mode,rate_value,amount,entry_type,tokens(token_no)").eq("doctor_id", id).order("created_at", { ascending: false }).limit(50)).data || []); setOpen(id); };
  const upd = async (d: any, patch: any) => { const { error } = await sb.from("doctors").update(patch).eq("id", d.id); if (error) alert(error.message); else load(); };
  return (
    <div className="space-y-3">
      {!lab.commission_enabled && <p className="border border-amber-400 rounded p-2">কমিশন বন্ধ আছে। সেটিংসে চালু করার আগে প্রযোজ্য আইন ও পেশাগত নিয়মে বৈধতা যাচাই করুন। বন্ধ থাকলে নতুন কমিশন জমা হয় না।</p>}
      <table className="w-full text-sm"><thead><tr className="text-left border-b"><th>ডাক্তার</th><th>অর্জিত</th><th>পরিশোধিত</th><th>বকেয়া</th><th>পরিশোধ</th></tr></thead>
        <tbody>{rows.map((r) => <Fragment key={r.doctor_id}><tr className="border-b"><td><button className="underline" onClick={() => entries(r.doctor_id)}>{r.full_name}</button></td><td>{L(r.accrued)}</td><td>{L(r.paid)}</td><td className="text-red-600">{L(r.outstanding)}</td>
          <td className="flex gap-1 py-1"><input className={I + " w-24"} type="number" value={v[r.doctor_id]?.amt || ""} onChange={(e) => setV({ ...v, [r.doctor_id]: { ...v[r.doctor_id], amt: e.target.value } })} />
            <select className={I} value={v[r.doctor_id]?.acc || ""} onChange={(e) => setV({ ...v, [r.doctor_id]: { ...v[r.doctor_id], acc: e.target.value } })}><option value="">অ্যাকাউন্ট</option>{acc.map((a) => <option key={a.id} value={a.id}>{a.name}</option>)}</select>
            <button className={B} onClick={() => settle(r)}>দিন</button></td></tr>
          {open === r.doctor_id && <tr key={r.doctor_id + "e"}><td colSpan={5} className="bg-slate-50 p-2"><table className="w-full text-xs"><tbody>{ent.map((x, i) => <tr key={i}><td>{new Date(x.created_at).toLocaleDateString("en-CA")}</td><td>{one(x.tokens)?.token_no}</td><td>{L(x.eligible_amount)}</td><td>{x.rate_value}{x.rate_mode === "percent" ? "%" : " fixed"}</td><td>{L(x.amount)}</td></tr>)}</tbody></table></td></tr>}</Fragment>)}</tbody></table>
      <p className="text-xs text-slate-500">অর্জন ও পরিশোধ আলাদা এন্ট্রি। পরিশোধ ক্যাশবুকে "প্রদান" হিসেবে যায়, ব্যয় হিসেবে নয়। বকেয়ার বেশি পরিশোধ করা যায় না। প্রতিটি এন্ট্রিতে তৈরির সময়ের হার সংরক্ষিত।</p>
      {can_edit(lab) && <div className="border rounded p-3 space-y-2"><b>ডাক্তারের কমিশন সেটিং</b><p className="text-xs text-slate-500">বদলালে শুধু নতুন টোকেনে প্রযোজ্য হয়, পুরোনো এন্ট্রি অপরিবর্তিত থাকে।</p>
        {docs.map((d) => <div key={d.id} className="flex flex-wrap gap-2 items-center"><span className="w-40">{d.full_name}</span>
          <select className={I} defaultValue={d.commission_mode} onChange={(e) => upd(d, { commission_mode: e.target.value })}><option value="percent">শতাংশ</option><option value="fixed">নির্দিষ্ট</option></select>
          <input className={I + " w-20"} type="number" defaultValue={d.commission_value} onBlur={(e) => +e.target.value !== +d.commission_value && upd(d, { commission_value: +e.target.value || 0 })} />
          <select className={I} defaultValue={d.commission_basis} onChange={(e) => upd(d, { commission_basis: e.target.value })}><option value="after_discount">ডিসকাউন্টের পরে</option><option value="before_discount">ডিসকাউন্টের আগে</option></select>
          <select className={I} defaultValue={d.commission_trigger} onChange={(e) => upd(d, { commission_trigger: e.target.value })}><option value="billing">বিলিংয়ের সময়</option><option value="release">রিপোর্ট প্রকাশের সময়</option></select></div>)}</div>}
    </div>);
}
const can_edit = (_: any) => true; // doctors UPDATE is enforced server-side (needs doctor.write); non-admins just get an error

function PlatformOnly() {
  return <div className="p-4"><div className="flex justify-between mb-3"><b className="text-lg">প্ল্যাটফর্ম</b><button className="underline" onClick={() => sb.auth.signOut()}>লগআউট</button></div><Platform /></div>;
}

const RN: Record<string, string> = { receptionist: "রিসেপশনিস্ট", lab_tech: "ল্যাব টেকনিশিয়ান", verifier: "ভেরিফায়ার", signatory: "স্বাক্ষরকারী", accountant: "হিসাবরক্ষক", admin: "অ্যাডমিন" };
const PN: Record<string, string> = { "token.create": "নতুন টোকেন তৈরি", "patient.read": "রোগীর তথ্য দেখা", "patient.write": "রোগী নিবন্ধন ও সম্পাদনা", "payment.record": "পেমেন্ট ও বকেয়া নেওয়া", "refund.record": "রিফান্ড দেওয়া",
  "sample.handle": "নমুনা সংগ্রহ ও প্রসেসিং", "result.read": "ফলাফল দেখা", "result.enter": "ফলাফল লেখা", "result.verify": "ফলাফল যাচাই", "result.authorize": "রিপোর্ট অনুমোদন", "result.release": "রিপোর্ট প্রকাশ", "result.amend": "প্রকাশিত রিপোর্ট সংশোধন",
  "finance.read": "আয়-ব্যয় ও ক্যাশবুক দেখা", "expense.write": "আয়-ব্যয় এন্ট্রি", "commission.read": "কমিশন দেখা", "commission.settle": "কমিশন পরিশোধ", "catalog.write": "ক্যাটালগ বদলানো (টেস্ট, ডাক্তার)", "settings.manage": "সেটিংস বদলানো" };
const PG: [string, string[]][] = [["টোকেন ও রোগী", ["token.create", "patient.read", "patient.write"]], ["পেমেন্ট", ["payment.record", "refund.record"]],
  ["ল্যাব কাজ", ["sample.handle", "result.read", "result.enter", "result.verify", "result.authorize", "result.release", "result.amend"]],
  ["হিসাব", ["finance.read", "expense.write", "commission.read", "commission.settle"]], ["ব্যবস্থাপনা (সাবধানে দিন)", ["catalog.write", "settings.manage"]]];

function Staff() {   // lab admin only: invite staff, set their permissions, switch them off
  const [rows, setRows] = useState<any[]>([]), [f, setF] = useState<any>({ role: "receptionist" }), [open, setOpen] = useState<string | null>(null), [draft, setDraft] = useState<Set<string>>(new Set()), [msg, setMsg] = useState("");
  const load = async () => { const r = await sb.rpc("staff_list"); if (r.error) setMsg("কর্মী তালিকা আনা যায়নি। ডাটাবেসে 007_staff.sql চালানো হয়েছে কি না দেখুন।"); setRows(r.data || []); };
  useEffect(() => { load(); }, []);
  const invite = async () => {
    if (!f.name || !f.email?.includes("@")) return alert("নাম ও সঠিক ইমেইল দিন");
    const { error } = await sb.rpc("staff_invite", { p_email: f.email, p_name: f.name, p_role: f.role, p_designation: null, p_perms: null });
    if (error) return alert(error.message);
    setMsg("আমন্ত্রণ পাঠানো হয়েছে। কর্মী এই ইমেইল দিয়ে সাইটে নিবন্ধন করলেই যুক্ত হবেন।"); setF({ role: f.role }); load();
  };
  const run = async (fn: string, args: any, ok: string) => { const { error } = await sb.rpc(fn, args); if (error) return alert(error.message); setMsg(ok); setOpen(null); load(); };
  const same = (r: any) => draft.size === r.role_defaults.length && r.role_defaults.every((x: string) => draft.has(x));
  return (
    <div className="space-y-3">
      <div className="border rounded p-3 space-y-2"><b>নতুন কর্মী যোগ করুন</b>
        <div className="flex flex-wrap gap-2"><input className={I} placeholder="কর্মীর নাম" value={f.name || ""} onChange={(e) => setF({ ...f, name: e.target.value })} />
          <input className={I} type="email" placeholder="ইমেইল" value={f.email || ""} onChange={(e) => setF({ ...f, email: e.target.value })} />
          <select className={I} value={f.role} onChange={(e) => setF({ ...f, role: e.target.value })}>{Object.entries(RN).filter(([k]) => k !== "admin").map(([k, v]) => <option key={k} value={k}>{v}</option>)}</select>
          <button className={B} onClick={invite}>আমন্ত্রণ পাঠান</button></div>
        <p className="text-xs text-slate-500">কর্মী নিজে এই ইমেইল দিয়ে সাইটে নিবন্ধন (ইমেইল যাচাইসহ) করলেই আপনার ল্যাবে যুক্ত হবেন। ভূমিকা বাছলে ওই ভূমিকার ডিফল্ট অনুমতি বসে, পরে আপনি কমবেশি করতে পারবেন।</p>
        {msg && <p className="text-teal-700 font-semibold">{msg}</p>}</div>
      <div className="overflow-x-auto"><table className="w-full text-sm"><thead><tr className="text-left border-b"><th>কর্মী</th><th>ভূমিকা</th><th>অবস্থা</th><th></th></tr></thead>
        <tbody>{rows.map((r) => <Fragment key={r.kind + r.id}><tr className={"border-b " + (r.is_active ? "" : "opacity-50")}>
          <td><b>{r.full_name}</b>{r.is_self && " (আপনি)"}<br /><span className="text-xs text-slate-500">{r.email}</span></td><td>{RN[r.role]}</td>
          <td>{r.kind === "invite" ? "আমন্ত্রিত (এখনো নিবন্ধন করেননি)" : r.is_active ? "সক্রিয়" : "বন্ধ"}</td>
          <td className="space-x-1 py-1">
            {r.kind === "invite" && <button className={B2} onClick={() => confirm("আমন্ত্রণ বাতিল করবেন?") && run("staff_cancel_invite", { p_invite: r.id }, "আমন্ত্রণ বাতিল হয়েছে।")}>আমন্ত্রণ বাতিল</button>}
            {r.kind === "member" && r.role !== "admin" && <>
              <button className={B2} onClick={() => { setOpen(open === r.id ? null : r.id); setDraft(new Set(r.perms)); }}>অনুমতি</button>
              {r.is_active ? <button className={B2} onClick={() => confirm("এই কর্মীকে বন্ধ করবেন? তিনি আর ঢুকতে পারবেন না।") && run("staff_set_active", { p_user: r.id, p_active: false }, "কর্মীকে বন্ধ করা হয়েছে, তিনি আর ঢুকতে পারবেন না।")}>বন্ধ করুন</button>
                : <button className={B2} onClick={() => run("staff_set_active", { p_user: r.id, p_active: true }, "কর্মী আবার চালু হয়েছেন।")}>আবার চালু করুন</button>}</>}</td></tr>
          {open === r.id && <tr><td colSpan={4}><div className="bg-slate-50 rounded p-3 text-black space-y-2">
            <div className="text-xs text-slate-600">{r.full_name}: অনুমতি ({same(r) ? "ভূমিকার ডিফল্ট" : "কাস্টম"})</div>
            {PG.map(([g, ks]) => <div key={g}><div className="text-xs font-bold text-slate-600">{g}</div>
              {ks.map((k) => <label key={k} className="block"><input type="checkbox" checked={draft.has(k)} onChange={(e) => { const d = new Set(draft); e.target.checked ? d.add(k) : d.delete(k); setDraft(d); }} /> {PN[k]}</label>)}</div>)}
            {(draft.has("result.authorize") || draft.has("result.release")) && <p className="text-amber-700 text-sm">⚠ রিপোর্ট অনুমোদন ও প্রকাশের অনুমতি শুধু যোগ্য ল্যাব কর্মীকেই দিন।</p>}
            {(draft.has("catalog.write") || draft.has("settings.manage")) && <p className="text-amber-700 text-sm">⚠ এই অনুমতি পেলে ব্যক্তিটি টেস্ট, মূল্য, ডাক্তার বা ল্যাবের তথ্য বদলাতে পারবেন।</p>}
            <div className="flex gap-2"><button className={B} onClick={() => run("staff_set_perms", { p_user: r.id, p_perms: same(r) ? null : [...draft] }, "অনুমতি সংরক্ষিত হয়েছে।")}>সংরক্ষণ</button>
              <button className={B2} onClick={() => setDraft(new Set(r.role_defaults))}>ভূমিকার ডিফল্টে ফিরুন</button><button className={B2} onClick={() => setOpen(null)}>বন্ধ</button></div></div></td></tr>}</Fragment>)}</tbody></table></div>
    </div>);
}

function Cash() {
  const [d, setD] = useState(today()), [r, setR] = useState<any[]>([]), [rc, setRc] = useState<any[] | null>(null);
  useEffect(() => { sb.rpc("cashbook", { p_date: d }).then((x) => setR(x.data || [])); }, [d]);
  return (
    <div className="space-y-2"><input className={I} type="date" value={d} onChange={(e) => setD(e.target.value)} />
      <table className="w-full text-sm"><thead><tr className="text-left border-b"><th>অ্যাকাউন্ট</th><th>প্রারম্ভিক</th><th>প্রাপ্তি</th><th>প্রদান</th><th>সমাপনী</th></tr></thead>
        <tbody>{r.map((x) => <tr key={x.account_id} className="border-b"><td>{x.account_name}</td><td>{L(x.opening)}</td><td>{L(x.receipts)}</td><td>{L(x.payments)}</td><td><b>{L(x.closing)}</b></td></tr>)}</tbody></table>
      <p className="text-xs text-slate-500">সমাপনী = প্রারম্ভিক + প্রাপ্তি − প্রদান। বিল করা কিন্তু অনাদায়ী টাকা এখানে আসে না।</p>
      <button className={B2} onClick={async () => setRc((await sb.rpc("reconcile")).data || [])}>রিকনসিলিয়েশন চালান</button>
      {rc && <p>{rc.length ? `${rc.length}টি অমিল পাওয়া গেছে` : "কোনো অমিল নেই"}</p>}{rc?.map((x, i) => <p key={i} className="text-red-600 text-sm">{x.kind}: {x.detail}</p>)}</div>);
}

function Catalog() {
  const [pr, setPr] = useState<any>({});
  const [t, setT] = useState<any>({}), [d, setD] = useState<any>({ mode: "percent", val: "0" }), [tests, setTests] = useState<any[]>([]), [docs, setDocs] = useState<any[]>([]);
  const load = async () => { setTests((await sb.from("tests").select("*").order("name_en")).data || []); setDocs((await sb.from("doctors").select("*").order("full_name")).data || []); };
  useEffect(() => { load(); }, []);
  const addT = async () => { const { error } = await sb.from("tests").insert({ test_code: t.code, name_bn: t.bn, name_en: t.en, standard_price: +t.price }); if (error) alert(error.message); else { setT({}); load(); } };
  const addD = async () => { const { error } = await sb.from("doctors").insert({ full_name: d.name, specialty: d.sp || null, commission_mode: d.mode, commission_value: +d.val || 0 }); if (error) alert(error.message); else { setD({ mode: "percent", val: "0" }); load(); } };
  const upd = async (table: string, id: string, patch: any) => { const { error } = await sb.from(table).update(patch).eq("id", id); if (error) alert(error.message); else load(); };
  const importDefaults = async () => { const { data, error } = await sb.rpc("import_default_tests"); if (error) return alert(error.message); alert(`${data}টি নতুন টেস্ট যোগ হয়েছে`); load(); };
  return (
    <div className="space-y-4"><div className="border rounded p-3 flex flex-wrap gap-2 items-center"><button className={B} onClick={importDefaults}>ডিফল্ট টেস্টের তালিকা যোগ করুন</button><span className="text-xs text-slate-500">সাধারণ টেস্ট ও তাদের নমুনা মূল্য একসাথে যোগ হবে। যে টেস্ট আগে থেকে আছে তা বাদ যাবে। পরে মূল্য বদলাতে পারবেন।</span></div><div className="flex flex-wrap gap-2"><b>নতুন টেস্ট</b>
      {[["code", "কোড"], ["bn", "বাংলা নাম"], ["en", "English"], ["price", "মূল্য"]].map(([k, p]) => <input key={k} className={I + " w-32"} placeholder={p} value={t[k] || ""} onChange={(e) => setT({ ...t, [k]: e.target.value })} />)}
      <button className={B} onClick={addT}>যোগ</button></div>
      <div className="overflow-x-auto"><table className="w-full text-sm"><thead><tr className="text-left border-b"><th>কোড</th><th>টেস্ট</th><th>মূল্য</th><th>অবস্থা</th><th></th></tr></thead>
        <tbody>{tests.map((x) => <tr key={x.id} className={"border-b " + (x.is_active ? "" : "opacity-50")}><td>{x.test_code}</td><td>{x.name_bn && x.name_bn !== x.name_en ? `${x.name_bn} / ${x.name_en}` : x.name_en}</td>
          <td className="flex gap-1 py-1"><input className={I + " w-24"} type="number" value={pr[x.id] ?? x.standard_price} onChange={(e) => setPr({ ...pr, [x.id]: e.target.value })} />
            {pr[x.id] !== undefined && <button className={B} onClick={async () => { const v = +pr[x.id]; if (pr[x.id] === "" || !(v >= 0)) return alert("সঠিক মূল্য দিন"); await upd("tests", x.id, { standard_price: v }); const { [x.id]: _, ...rest } = pr; setPr(rest); }}>সংরক্ষণ</button>}</td>
          <td>{x.is_active ? "চালু" : "বাদ"}</td>
          <td>{x.is_active ? <button className={B2} onClick={() => { if (confirm("এই টেস্ট বাদ দিলে নতুন টোকেনে আর আসবে না। আগের টোকেন ও রিপোর্ট অপরিবর্তিত থাকবে। বাদ দেবেন?")) upd("tests", x.id, { is_active: false }); }}>বাদ দিন</button>
            : <button className={B2} onClick={() => upd("tests", x.id, { is_active: true })}>আবার চালু করুন</button>}</td></tr>)}</tbody></table></div>
      <p className="text-xs text-slate-500">মূল্য বদলালে শুধু নতুন টোকেনে প্রযোজ্য হয়, আগের টোকেনের মূল্য অপরিবর্তিত থাকে। "বাদ দিন" মানে তালিকা থেকে সরানো; আগের হিসাব ও রিপোর্ট ঠিক রাখতে একেবারে মোছা হয় না।</p>
      <div className="flex flex-wrap gap-2"><b>নতুন ডাক্তার</b><input className={I} placeholder="নাম" value={d.name || ""} onChange={(e) => setD({ ...d, name: e.target.value })} />
        <input className={I} placeholder="বিশেষত্ব" value={d.sp || ""} onChange={(e) => setD({ ...d, sp: e.target.value })} />
        <select className={I} value={d.mode} onChange={(e) => setD({ ...d, mode: e.target.value })}><option value="percent">শতাংশ</option><option value="fixed">নির্দিষ্ট</option></select>
        <input className={I + " w-20"} type="number" value={d.val} onChange={(e) => setD({ ...d, val: e.target.value })} /><button className={B} onClick={addD}>যোগ</button></div>
      <div className="overflow-x-auto"><table className="w-full text-sm"><thead><tr className="text-left border-b"><th>ডাক্তার</th><th>বিশেষত্ব</th><th>অবস্থা</th><th></th></tr></thead>
        <tbody>{docs.map((x) => <tr key={x.id} className={"border-b " + (x.is_active ? "" : "opacity-50")}><td>{x.full_name}</td><td>{x.specialty}</td><td>{x.is_active ? "চালু" : "বাদ"}</td>
          <td>{x.is_active ? <button className={B2} onClick={() => { if (confirm("এই ডাক্তার বাদ দিলে নতুন টোকেনের তালিকায় আর আসবে না। আগের হিসাব ও বকেয়া কমিশন থাকবে। বাদ দেবেন?")) upd("doctors", x.id, { is_active: false }); }}>বাদ দিন</button>
            : <button className={B2} onClick={() => upd("doctors", x.id, { is_active: true })}>আবার চালু করুন</button>}</td></tr>)}</tbody></table></div>
      <p className="text-xs text-slate-500">কমিশন কার্যকর হয় শুধু সেটিংসে "কমিশন চালু" করলে। রিপোর্ট টেমপ্লেট এখনো Supabase Table Editor থেকে (report_templates) যোগ করতে হবে।</p></div>);
}

function Settings({ lab, reload }: any) {
  const [f, setF] = useState<any>({ name: lab.name, address: lab.address || "", phone: lab.phone || "", commission_enabled: lab.commission_enabled });
  const save = async (extra: any = {}) => { const { error } = await sb.from("labs").update({ ...f, ...extra }).eq("id", lab.id); if (error) alert(error.message); else reload(); };
  const logo = (file?: File) => { if (!file) return; const rd = new FileReader(); rd.onload = () => { const im = new Image(); im.onload = () => {
    const s = Math.min(1, 240 / Math.max(im.width, im.height)), cv = document.createElement("canvas"); cv.width = Math.round(im.width * s); cv.height = Math.round(im.height * s);
    cv.getContext("2d")!.drawImage(im, 0, 0, cv.width, cv.height); let d = cv.toDataURL("image/png"); if (d.length > 150000) d = cv.toDataURL("image/jpeg", 0.85); save({ logo: d }); };
    im.src = rd.result as string; }; rd.readAsDataURL(file); };
  return (
    <div className="space-y-3 max-w-xl"><input className={I + " w-full text-lg"} placeholder="ল্যাবের নাম" value={f.name} onChange={(e) => setF({ ...f, name: e.target.value })} />
      <input className={I + " w-full"} placeholder="ঠিকানা" value={f.address} onChange={(e) => setF({ ...f, address: e.target.value })} />
      <input className={I + " w-full"} placeholder="মোবাইল" value={f.phone} onChange={(e) => setF({ ...f, phone: e.target.value })} />
      <div className="flex gap-2 items-center">লোগো: <input type="file" accept="image/*" onChange={(e) => logo(e.target.files?.[0])} />{lab.logo && <button className={B2} onClick={() => save({ logo: null })}>সরান</button>}</div>
      <label className="block"><input type="checkbox" checked={f.commission_enabled} onChange={(e) => setF({ ...f, commission_enabled: e.target.checked })} /> কমিশন চালু (আগে প্রযোজ্য আইন ও পেশাগত নিয়মে বৈধতা যাচাই করুন)</label>
      <button className={B} onClick={() => save()}>সংরক্ষণ</button>
      <div className="bg-white text-black p-3 border rounded"><Head lab={{ ...lab, ...f }} /></div></div>);
}

function Inner() {
  const [s, setS] = useState<any>(null), [ready, setReady] = useState(false), [prof, setProf] = useState<any>(null), [lab, setLab] = useState<any>(null), [perms, setPerms] = useState<Set<string>>(new Set());
  const [tab, setTab] = useState("tok"), [doc, setDoc] = useState<any>(null), [st, setSt] = useState<any>(null), [pa, setPa] = useState(false), [permInfo, setPermInfo] = useState(""), [paper, setPaper] = useState<string>(() => { try { return localStorage.getItem("paper") || "58"; } catch { return "58"; } }), [fs, setFs] = useState<string>(() => { try { return localStorage.getItem("fs") || "1"; } catch { return "1"; } });
  useEffect(() => { sb.auth.getSession().then(({ data }) => { setS(data.session); setReady(true); });
    const { data } = sb.auth.onAuthStateChange((_, x) => setS(x)); return () => data.subscription.unsubscribe(); }, []);
  const load = async () => { if (!s) { setProf(null); return; }
    setPa(!!(await sb.rpc("is_platform_admin")).data);
    let { data: p } = await sb.from("profiles").select("*").eq("id", s.user.id).maybeSingle();
    if (!p && (await sb.rpc("claim_invite")).data) p = (await sb.from("profiles").select("*").eq("id", s.user.id).maybeSingle()).data;   // staff invited by a lab admin join that lab
    setProf(p || false);
    if (p) { const ms = one((await sb.rpc("my_lab_status")).data); setSt(ms);
      if (ms?.status === "active") { setLab((await sb.from("labs").select("*").single()).data);
        const mp = await sb.rpc("my_permissions"), rpcList = (mp.data as string[] | null) ?? null;   // falls back to role defaults if 007_staff.sql has not been run, or the list came back empty for an admin
        let list: string[] = rpcList || [];
        if (mp.error || rpcList === null || (rpcList.length === 0 && p.role === "admin")) {
          const fb = await sb.from("role_permissions").select("permission").eq("role", p.role); list = (fb.data || []).map((x: any) => x.permission);
          setPermInfo(`role=${p.role}; my_permissions: ${mp.error ? mp.error.message : rpcList === null ? "null" : "empty"}; fallback=${fb.error ? fb.error.message : list.length}`);
        } else setPermInfo("");
        setPerms(new Set(list)); } } };
  useEffect(() => { load(); }, [s]);
  if (!ready) return null; if (!s) return <Login />; if (prof === null) return <p className="p-4">লোড হচ্ছে…</p>;
  if (prof === false) return pa ? <PlatformOnly /> : <CreateLab done={load} />;
  if (st && st.status !== "active") return pa ? <PlatformOnly /> : <Pending st={st} />;   // platform owner is never locked out by their own pending lab
  if (!lab) return <p className="p-4">লোড হচ্ছে…</p>;
  const can = (p: string) => perms.has(p);
  const tabs = [["tok", "নতুন টোকেন", can("token.create")], ["dues", "বকেয়া", can("payment.record")], ["lab", "ল্যাব কাজ", can("result.read") || can("sample.handle")],
    ["money", "আয়-ব্যয়", can("expense.write") || can("finance.read")], ["com", "কমিশন", can("commission.read")], ["cash", "ক্যাশবুক", can("finance.read")], ["cat", "ক্যাটালগ", can("catalog.write")], ["set", "সেটিংস", can("settings.manage")], ["staff", "কর্মী", can("user.manage")], ["plat", "প্ল্যাটফর্ম", pa]].filter((x) => x[2]);
  const show = (node: any) => setDoc(node);
  return (<>
    <div className="noprint"><header className="bg-teal-700 text-white px-4 py-2 flex justify-between"><b className="text-lg">{lab?.name}</b>
      <span>{prof.full_name} ({prof.role}) <button className="underline ml-2" onClick={() => sb.auth.signOut()}>লগআউট</button></span></header>
      <nav className="flex gap-2 p-2 overflow-x-auto border-b">{tabs.map(([k, n]: any) => <button key={k} className={tab === k ? B : B2} onClick={() => setTab(k)}>{n}</button>)}</nav>
      {tabs.length === 0 && <div className="p-3 m-3 border border-amber-400 rounded text-sm space-y-2"><p>অনুমতি লোড হয়নি। লগআউট করে আবার লগইন করুন। সমস্যা থাকলে এই বার্তার স্ক্রিনশট পাঠান:</p><p className="font-mono text-xs break-all">{permInfo || "—"}</p><button className={B2} onClick={() => load()}>আবার চেষ্টা করুন</button></div>}
      <main className="p-3 max-w-5xl mx-auto">
        {tab === "tok" && <Tok show={(_: any, id: string) => show(<Receipt id={id} lab={lab} />)} />}
        {tab === "dues" && <Dues show={show} />}{tab === "lab" && <Lab can={can} show={show} lab={lab} />}
        {tab === "money" && <Money lab={lab} />}{tab === "com" && <Commission lab={lab} />}{tab === "cash" && <Cash />}{tab === "cat" && <Catalog />}{tab === "set" && <Settings lab={lab} reload={load} />}{tab === "staff" && <Staff />}{tab === "plat" && <Platform />}</main></div>
    {doc && <PaperCtx.Provider value={paper}><FsCtx.Provider value={+fs}><div className="ov fixed inset-0 bg-white text-black overflow-auto p-4 print:p-0 z-50"><style>{`@media print{@page{size:${PS[paper].pg};margin:${paper === "A4" ? "12mm" : "0"}}}`}</style>
      <div className="noprint mb-3 flex gap-2 items-center"><button className={B} onClick={() => window.print()}>প্রিন্ট</button><button className={B2} onClick={() => setDoc(null)}>বন্ধ</button><span>কাগজ:</span>
        <select className={I} value={paper} onChange={(e) => { setPaper(e.target.value); try { localStorage.setItem("paper", e.target.value); } catch {} }}><option value="58">৫৮ মিমি</option><option value="80">৮০ মিমি</option><option value="A4">A4</option></select><span>লেখা:</span><select className={I} value={fs} onChange={(e) => { setFs(e.target.value); try { localStorage.setItem("fs", e.target.value); } catch {} }}><option value="1">স্বাভাবিক</option><option value="1.25">বড়</option><option value="1.5">আরও বড়</option></select></div>
      <div className="mx-auto" style={{ width: PS[paper].w, maxWidth: "100%", fontSize: PS[paper].f * +fs }}>{doc}</div></div></FsCtx.Provider></PaperCtx.Provider>}
  </>);
}

import { LangBtn } from "./i18n";
export default function App() { return <><Inner /><LangBtn /></>; }

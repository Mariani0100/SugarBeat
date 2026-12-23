import { initializeApp } from "https://www.gstatic.com/firebasejs/10.14.1/firebase-app.js";
import {
  getAuth,
  createUserWithEmailAndPassword,
  signInWithEmailAndPassword,
  sendEmailVerification,
  sendPasswordResetEmail,
  signOut,
  onAuthStateChanged,
} from "https://www.gstatic.com/firebasejs/10.14.1/firebase-auth.js";
import {
  getFirestore,
  collection,
  doc,
  getDoc,
  getDocs,
  setDoc,
  addDoc,
  updateDoc,
  query,
  where,
  orderBy,
  limit,
  onSnapshot,
} from "https://www.gstatic.com/firebasejs/10.14.1/firebase-firestore.js";

// =========================================================================
// 1. FIREBASE CONFIGURATION (Public web client config; security enforced by firestore.rules)
// =========================================================================
const firebaseConfig = {
  apiKey: "AIzaSyD0N1U9g8EujswtMSCAmT78nrtHoiueuGE",
  authDomain: "chroniccare-app.firebaseapp.com",
  projectId: "chroniccare-app",
  storageBucket: "chroniccare-app.firebasestorage.app",
  messagingSenderId: "167536348351",
  appId: "1:167536348351:web:85df95d6e73ddda0d88a0a",
  measurementId: "G-YMTPJK3W0V",
};

const app = initializeApp(firebaseConfig);
const auth = getAuth(app);
const db = getFirestore(app);

// =========================================================================
// 2. APPLICATION STATE
// =========================================================================
let currentDoctor = null;
let isSuperAdminSession = false;
let isRegistering = false;
let unverifiedUserPending = null;

let adminDoctorsSub = null;
let allDoctorsList = [];
let adminFilterMode = "pending";

let linkedPatientsSub = null;
let alertsSub = null;
let linkedPatientsData = [];
let allAlerts = [];
let knownAlertIds = new Set();
let isInitialAlertsLoad = true;

let selectedPatientDetail = null;
let detailRangeFilter = "30d"; // '7d', '30d', '90d', 'all'
let detailVisibleLimit = 25;
let detailHasLoadedAllHistory = false;
const chartInstances = { bp: null, glucose: null };

// Date.now()-based 15-minute Idle Auto-Logout (immune to background tab throttling)
const IDLE_LIMIT_MS = 15 * 60 * 1000;
let lastActivityAt = Date.now();
let idleIntervalId = null;

// =========================================================================
// 3. DOM HELPERS
// =========================================================================
const el = (id) => document.getElementById(id);

const authSection = el("auth-section");
const portalSection = el("portal-section");
const adminSection = el("admin-section");
const adminLoginModal = el("admin-login-modal");
const qrModal = el("qr-modal");
const confirmModal = el("confirm-modal");
const resetModal = el("reset-modal");
const sidebarBackdrop = el("sidebar-backdrop");

const tabLogin = el("tab-login");
const tabRegister = el("tab-register");
const loginForm = el("login-form");
const registerForm = el("register-form");
const authBanner = el("auth-banner");
const authBannerText = el("auth-banner-text");
const btnResendVerification = el("btn-resend-verification");

const viewPatients = el("view-patients");
const viewPatientDetail = el("view-patient-detail");
const viewAlerts = el("view-alerts");
const navTabPatients = el("nav-tab-patients");
const navTabAlerts = el("nav-tab-alerts");
const navAlertBadge = el("nav-alert-badge");

// =========================================================================
// 4. THEME, DRAWER, PASSWORD TOGGLE & MODAL HELPERS
// =========================================================================
function applyTheme(theme) {
  const mode = theme === "dark" ? "dark" : "light";
  document.documentElement.setAttribute("data-theme", mode);
  try {
    localStorage.setItem("sugarbeat_portal_theme", mode);
  } catch (_) {}

  if (
    selectedPatientDetail &&
    !viewPatientDetail.classList.contains("hidden")
  ) {
    const { hasHtn, hasDm } = getConditionFlags(selectedPatientDetail.patient);
    const { filteredRecords } = getFilteredDetailData();
    renderDetailCharts(filteredRecords, hasHtn, hasDm);
  }
}

applyTheme(localStorage.getItem("sugarbeat_portal_theme") || "light");

document.querySelectorAll("[data-toggle-theme]").forEach((btn) => {
  btn.addEventListener("click", () => {
    const current = document.documentElement.getAttribute("data-theme");
    applyTheme(current === "dark" ? "light" : "dark");
  });
});

document.querySelectorAll("[data-toggle-password]").forEach((btn) => {
  btn.addEventListener("click", () => {
    const input = document.getElementById(btn.dataset.togglePassword);
    if (!input) return;
    const isMasked = input.type === "password";
    input.type = isMasked ? "text" : "password";
    btn.querySelector(".icon-eye")?.classList.toggle("hidden", isMasked);
    btn.querySelector(".icon-eye-off")?.classList.toggle("hidden", !isMasked);
  });
});

function closeDrawers() {
  el("portal-sidebar")?.classList.remove("open");
  el("admin-sidebar")?.classList.remove("open");
  sidebarBackdrop?.classList.remove("open");
}

document.querySelectorAll("[data-open-sidebar]").forEach((btn) => {
  btn.addEventListener("click", () => {
    closeDrawers();
    el(btn.dataset.openSidebar)?.classList.add("open");
    sidebarBackdrop?.classList.add("open");
  });
});
sidebarBackdrop?.addEventListener("click", closeDrawers);

function showConfirmDialog(title, message) {
  return new Promise((resolve) => {
    el("confirm-modal-title").textContent = title;
    el("confirm-modal-message").textContent = message;
    confirmModal.classList.remove("hidden");

    const okBtn = el("btn-confirm-ok");
    const cancelBtn = el("btn-confirm-cancel");

    const cleanup = (result) => {
      confirmModal.classList.add("hidden");
      okBtn.removeEventListener("click", onOk);
      cancelBtn.removeEventListener("click", onCancel);
      resolve(result);
    };
    const onOk = () => cleanup(true);
    const onCancel = () => cleanup(false);

    okBtn.addEventListener("click", onOk);
    cancelBtn.addEventListener("click", onCancel);
  });
}

// =========================================================================
// 5. UTILITY & SECURITY HELPERS
// =========================================================================
function escapeHtml(str) {
  if (str === null || str === undefined) return "";
  return String(str)
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;")
    .replace(/'/g, "&#39;");
}

function mapAuthError(err) {
  const code = err?.code || "";
  switch (code) {
    case "auth/invalid-credential":
    case "auth/wrong-password":
    case "auth/user-not-found":
      return "Incorrect email or password.";
    case "auth/email-already-in-use":
      return "An account with this email already exists.";
    case "auth/weak-password":
      return "Password must be at least 10 characters long.";
    case "auth/invalid-email":
      return "Please enter a valid email address.";
    case "auth/too-many-requests":
      return "Too many attempts. Please wait a minute and try again.";
    case "auth/network-request-failed":
      return "Network error. Please check your internet connection.";
    case "auth/operation-not-allowed":
      return "Email/Password sign-in is disabled in Firebase Authentication.";
    case "permission-denied":
    case "firestore/permission-denied":
      return "Database permission denied. Ensure the latest firestore.rules are deployed.";
    default:
      return err?.message || "Authentication failed. Please try again.";
  }
}

async function writeAuditLog(action, targetId = "", details = "") {
  const user = auth.currentUser;
  if (!user) return;
  try {
    await addDoc(collection(db, "audit_logs"), {
      actorId: user.uid,
      actorEmail: user.email || "",
      actorRole: isSuperAdminSession ? "super_admin" : "doctor",
      action,
      targetId: String(targetId || ""),
      details: String(details || "").slice(0, 200),
      timestamp: new Date().toISOString(),
    });
  } catch (err) {
    console.warn("Audit log write failed:", err?.code, err?.message);
  }
}

function parseDate(val) {
  if (!val) return null;
  if (val instanceof Date) return val;
  if (typeof val === "string") {
    const d = new Date(val);
    return Number.isNaN(d.getTime()) ? null : d;
  }
  if (typeof val.toDate === "function") return val.toDate();
  return null;
}

function formatDateTime(val) {
  const d = parseDate(val);
  if (!d) return "--";
  return d.toLocaleString("en-MY", {
    day: "2-digit",
    month: "short",
    year: "numeric",
    hour: "2-digit",
    minute: "2-digit",
    hour12: false,
  });
}

function formatShortDate(val) {
  const d = parseDate(val);
  if (!d) return "--";
  return d.toLocaleDateString("en-MY", {
    day: "2-digit",
    month: "short",
    year: "numeric",
  });
}

function getInitials(name) {
  const parts = String(name || "DR")
    .replace(/^Dr\.?\s*/i, "")
    .trim()
    .split(/\s+/)
    .filter(Boolean);
  if (parts.length === 0) return "DR";
  if (parts.length === 1) return parts[0].slice(0, 2).toUpperCase();
  return (parts[0][0] + parts[1][0]).toUpperCase();
}

function showToast(message, type = "info") {
  const container = el("toast-container");
  if (!container) return;
  const toast = document.createElement("div");
  toast.className = `toast ${
    type === "alert" ? "toast-alert" : type === "success" ? "toast-success" : ""
  }`;
  toast.innerHTML = `<span class="font-medium leading-snug">${escapeHtml(message)}</span>`;
  container.appendChild(toast);
  setTimeout(() => toast.remove(), 4500);
}

function showAuthBanner(message, variant = "error", allowResend = false) {
  authBanner.classList.remove("hidden", "alert-panel-red", "alert-panel-info");
  authBanner.style.background = "";
  authBanner.style.color = "";
  authBanner.style.border = "";

  if (variant === "success") {
    authBanner.style.background = "var(--status-success-bg)";
    authBanner.style.color = "var(--status-success-text)";
    authBanner.style.border = "1px solid var(--status-success-border)";
  } else if (variant === "warning") {
    authBanner.style.background = "var(--status-warning-bg)";
    authBanner.style.color = "var(--status-warning-text)";
    authBanner.style.border = "1px solid var(--status-warning-border)";
  } else {
    authBanner.classList.add("alert-panel-red");
  }
  authBannerText.textContent = message;
  btnResendVerification.classList.toggle("hidden", !allowResend);
}

function hideAuthBanner() {
  authBanner.classList.add("hidden");
  btnResendVerification.classList.add("hidden");
}

function computeAgeFromPatient(p) {
  const dob = parseDate(p.dateOfBirth);
  if (dob) {
    const now = new Date();
    let age = now.getFullYear() - dob.getFullYear();
    const m = now.getMonth() - dob.getMonth();
    if (m < 0 || (m === 0 && now.getDate() < dob.getDate())) age--;
    return Math.max(0, age);
  }
  return p.userAge ?? "--";
}

function computeBmiFromPatient(p) {
  if (p.userWeight && p.userHeight && p.userHeight > 0) {
    const hm = p.userHeight / 100.0;
    return (p.userWeight / (hm * hm)).toFixed(1);
  }
  if (p.userBmi !== undefined && p.userBmi !== null) {
    return Number(p.userBmi).toFixed(1);
  }
  return "--";
}

function getConditionFlags(patient) {
  const conds = Array.isArray(patient.userConditions)
    ? patient.userConditions
    : [];
  const hasHtn = conds.includes("Hypertension");
  const hasDm = conds.includes("Diabetes");
  let label = "Unassigned";
  if (hasHtn && hasDm) label = "Comorbid (Both)";
  else if (hasHtn) label = "Hypertension";
  else if (hasDm) label = "Diabetes";
  return { hasHtn, hasDm, label };
}

function getPatientEmergencyContacts(patient) {
  let contacts = [];
  if (Array.isArray(patient.emergencyContacts)) {
    contacts = patient.emergencyContacts
      .filter(
        (c) =>
          c && (String(c.phone || "").trim() || String(c.name || "").trim()),
      )
      .map((c) => ({
        name: String(c.name || "Emergency Contact").trim(),
        relationship: String(c.relationship || "").trim(),
        phone: String(c.phone || "").trim(),
        isPrimary: c.isPrimary === true,
      }));
  }
  if (
    contacts.length === 0 &&
    patient.emergencyContact &&
    String(patient.emergencyContact).trim()
  ) {
    contacts = [
      {
        name: "Emergency Contact",
        relationship: "",
        phone: String(patient.emergencyContact).trim(),
        isPrimary: true,
      },
    ];
  }
  contacts.sort((a, b) => Number(b.isPrimary) - Number(a.isPrimary));
  return contacts;
}

function formatMedSchedule(m) {
  const times = [];
  if (m.medReminderTime) times.push(m.medReminderTime);
  if (m.medSecondReminderTime && m.medFrequency !== "Once daily") {
    times.push(m.medSecondReminderTime);
  }
  if (
    m.medThirdReminderTime &&
    (m.medFrequency === "3 times daily" || m.medFrequency === "3 times")
  ) {
    times.push(m.medThirdReminderTime);
  }
  return times.join(", ") || "--";
}

// MOH Malaysia CPG Hypertension (2018 Table 1-A) & T2DM (2020)
function evaluateClinicalRisk(record, hasHtn, hasDm) {
  if (!record) {
    return {
      combinedRisk: "UNKNOWN",
      bpRisk: "UNKNOWN",
      glucoseRisk: "UNKNOWN",
      bpDiagnosis: "No readings recorded",
      glucoseDiagnosis: "No readings recorded",
      clinicalSummary: "No vital parameters logged for active diagnosis.",
    };
  }

  let bpRisk = "UNKNOWN";
  let bpDiagnosis = hasHtn
    ? "No BP logged"
    : "Not monitored (Diabetes-only profile)";
  if (hasHtn && record.systolic != null && record.diastolic != null) {
    const s = Number(record.systolic);
    const d = Number(record.diastolic);
    if (s >= 180 || d >= 110) {
      bpRisk = "HIGH";
      bpDiagnosis = "Hypertension Stage 3 (Severe)";
    } else if (s >= 160 || d >= 100) {
      bpRisk = "HIGH";
      bpDiagnosis = "Hypertension Stage 2 (Moderate)";
    } else if (s >= 140 || d >= 90) {
      bpRisk = "HIGH";
      bpDiagnosis =
        s >= 140 && d < 90
          ? "Hypertension Stage 1 (Isolated Systolic)"
          : "Hypertension Stage 1 (Mild)";
    } else if (s >= 130 || d >= 85) {
      bpRisk = "MODERATE";
      bpDiagnosis = "At Risk / Prehypertension";
    } else if (s >= 120 || d >= 80) {
      bpRisk = "LOW";
      bpDiagnosis = "Normal Blood Pressure";
    } else {
      bpRisk = "LOW";
      bpDiagnosis = "Optimal Blood Pressure";
    }
  }

  let glucoseRisk = "UNKNOWN";
  let glucoseDiagnosis = hasDm
    ? "No Glucose logged"
    : "Not monitored (Hypertension-only profile)";
  if (hasDm && record.glucoseValue != null) {
    const g = Number(record.glucoseValue);
    const type = (record.glucoseType || "Before meal").trim();
    if (g < 3.9) {
      glucoseRisk = "HIGH";
      glucoseDiagnosis = "Hypoglycemia Alert (< 3.9 mmol/L)";
    } else if (type === "Before meal") {
      if (g >= 10.0) {
        glucoseRisk = "HIGH";
        glucoseDiagnosis = "High Before-meal Glucose";
      } else if (g > 7.0) {
        glucoseRisk = "MODERATE";
        glucoseDiagnosis = "Elevated Before-meal Glucose";
      } else {
        glucoseRisk = "LOW";
        glucoseDiagnosis = "Normal Before-meal Glucose";
      }
    } else if (type === "Fasting") {
      if (g >= 7.0) {
        glucoseRisk = "HIGH";
        glucoseDiagnosis = "High Fasting Glucose";
      } else if (g >= 5.6) {
        glucoseRisk = "MODERATE";
        glucoseDiagnosis = "Impaired Fasting Glucose";
      } else {
        glucoseRisk = "LOW";
        glucoseDiagnosis = "Normal Fasting Glucose";
      }
    } else {
      if (g >= 11.1) {
        glucoseRisk = "HIGH";
        glucoseDiagnosis = "High Post-meal (2h) Glucose";
      } else if (g >= 8.5) {
        glucoseRisk = "MODERATE";
        glucoseDiagnosis = "Elevated Post-meal (2h) Glucose";
      } else {
        glucoseRisk = "LOW";
        glucoseDiagnosis = "Normal Post-meal (2h) Glucose";
      }
    }
  }

  let combinedRisk = "UNKNOWN";
  let clinicalSummary = "No active parameters to evaluate.";
  if (bpRisk === "HIGH" && glucoseRisk === "HIGH") {
    combinedRisk = "HIGH";
    clinicalSummary =
      "High risk (Both flagged): Both BP and blood glucose are in the high-risk range.";
  } else if (bpRisk === "HIGH" || glucoseRisk === "HIGH") {
    combinedRisk = "HIGH";
    clinicalSummary = "High risk detected in one vital parameter.";
  } else if (bpRisk === "MODERATE" && glucoseRisk === "MODERATE") {
    combinedRisk = "MODERATE";
    clinicalSummary =
      "Moderate risk (Both flagged): Both BP and blood glucose are moderately elevated above target range.";
  } else if (bpRisk === "MODERATE" || glucoseRisk === "MODERATE") {
    combinedRisk = "MODERATE";
    clinicalSummary = "Moderate risk: One parameter is above target range.";
  } else if (bpRisk === "LOW" && glucoseRisk === "LOW") {
    combinedRisk = "LOW";
    clinicalSummary =
      "All active recorded parameters are within optimal/normal ranges.";
  } else if (bpRisk !== "UNKNOWN" || glucoseRisk !== "UNKNOWN") {
    combinedRisk = bpRisk !== "UNKNOWN" ? bpRisk : glucoseRisk;
    clinicalSummary = "Evaluated based on single active diagnostic metric.";
  }

  return {
    combinedRisk,
    bpRisk,
    glucoseRisk,
    bpDiagnosis,
    glucoseDiagnosis,
    clinicalSummary,
  };
}

function renderTrafficLightHtml(riskLevel) {
  const r = (riskLevel || "UNKNOWN").toUpperCase();
  const badgeClass =
    r === "HIGH"
      ? "badge-high"
      : r === "MODERATE"
        ? "badge-moderate"
        : r === "LOW"
          ? "badge-low"
          : "badge-neutral";
  const label = r === "UNKNOWN" ? "NO DATA" : r;
  return `
    <div class="inline-flex items-center gap-1.5">
      <span class="clinical-traffic-light" title="${escapeHtml(label)}">
        <span class="clinical-dot low ${r === "LOW" ? "active" : ""}"></span>
        <span class="clinical-dot moderate ${r === "MODERATE" ? "active" : ""}"></span>
        <span class="clinical-dot high ${r === "HIGH" ? "active" : ""}"></span>
      </span>
      <span class="badge-clinical ${badgeClass}">${escapeHtml(label)}</span>
    </div>
  `;
}

function wipeSensitiveDom() {
  selectedPatientDetail = null;
  detailRangeFilter = "30d";
  detailVisibleLimit = 25;
  detailHasLoadedAllHistory = false;
  linkedPatientsData = [];
  allAlerts = [];
  allDoctorsList = [];
  knownAlertIds = new Set();
  isInitialAlertsLoad = true;

  Object.keys(chartInstances).forEach((k) => {
    if (chartInstances[k]) {
      chartInstances[k].destroy();
      chartInstances[k] = null;
    }
  });

  [
    "patients-table-body",
    "quick-alerts-rail",
    "alerts-inbox-list",
    "detail-profile-card",
    "detail-risk-insights",
    "detail-medications",
    "detail-readings-body",
    "admin-doctors-table-body",
  ].forEach((id) => {
    const node = el(id);
    if (node) node.innerHTML = "";
  });

  el("nav-alert-badge")?.classList.add("hidden");
  el("detail-readings-footer")?.classList.add("hidden");
}

// =========================================================================
// 6. AUTHENTICATION & DOCTOR REGISTRATION (MMC Number Removed)
// =========================================================================
function switchAuthTab(mode) {
  hideAuthBanner();
  if (mode === "login") {
    tabLogin.classList.add("active");
    tabRegister.classList.remove("active");
    loginForm.classList.remove("hidden");
    registerForm.classList.add("hidden");
  } else {
    tabRegister.classList.add("active");
    tabLogin.classList.remove("active");
    registerForm.classList.remove("hidden");
    loginForm.classList.add("hidden");
  }
}

tabLogin.addEventListener("click", () => switchAuthTab("login"));
tabRegister.addEventListener("click", () => switchAuthTab("register"));

function makeRandomDoctorCode() {
  const chars = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
  let suffix = "";
  const randomBuf = new Uint32Array(6);
  crypto.getRandomValues(randomBuf);
  for (let i = 0; i < 6; i++) {
    suffix += chars.charAt(randomBuf[i] % chars.length);
  }
  return `DR-${suffix}`;
}

async function generateUniqueDoctorCode() {
  for (let attempt = 0; attempt < 5; attempt++) {
    const code = makeRandomDoctorCode();
    try {
      const snap = await getDocs(
        query(
          collection(db, "doctors"),
          where("status", "==", "Verified"),
          where("doctorCode", "==", code),
          limit(1),
        ),
      );
      if (snap.empty) return code;
    } catch (_) {
      return code;
    }
  }
  return `DR-${Date.now().toString().slice(-6)}`;
}

registerForm.addEventListener("submit", async (e) => {
  e.preventDefault();
  hideAuthBanner();

  const fullName = el("reg-name").value.trim();
  const email = el("reg-email").value.trim();
  const password = el("reg-password").value;
  const clinicName = el("reg-clinic").value.trim();
  const btn = el("btn-register");

  if (password.length < 10) {
    showAuthBanner("Password must be at least 10 characters long.");
    return;
  }

  btn.disabled = true;
  btn.textContent = "Submitting Registration...";
  isRegistering = true;

  try {
    const cred = await createUserWithEmailAndPassword(auth, email, password);
    const doctorCode = await generateUniqueDoctorCode();

    await setDoc(doc(db, "doctors", cred.user.uid), {
      doctorId: cred.user.uid,
      fullName,
      email,
      clinicName,
      doctorCode,
      role: "doctor",
      status: "Pending",
      createdAt: new Date().toISOString(),
    });

    await sendEmailVerification(cred.user);
    unverifiedUserPending = cred.user;

    switchAuthTab("login");
    showAuthBanner(
      `Registration submitted! Doctor Code: ${doctorCode}. Verification link sent to ${email} (check Spam/Junk too).`,
      "success",
      true,
    );
    showToast("Registration submitted to Super Admin queue.", "success");
    registerForm.reset();
  } catch (err) {
    console.error("Registration error:", err?.code, err?.message);
    showAuthBanner(mapAuthError(err));
  } finally {
    isRegistering = false;
    btn.disabled = false;
    btn.textContent = "Submit Registration";
  }
});

loginForm.addEventListener("submit", async (e) => {
  e.preventDefault();
  hideAuthBanner();

  const email = el("login-email").value.trim();
  const password = el("login-password").value;
  const btn = el("btn-login");

  btn.disabled = true;
  btn.textContent = "Signing In...";

  try {
    const cred = await signInWithEmailAndPassword(auth, email, password);
    await cred.user.reload();
    if (!cred.user.emailVerified) {
      unverifiedUserPending = cred.user;
      showAuthBanner(
        `Your email (${cred.user.email}) is not verified yet. Please verify your inbox or resend below.`,
        "warning",
        true,
      );
    }
  } catch (err) {
    console.error("Login error:", err?.code, err?.message);
    showAuthBanner(mapAuthError(err));
  } finally {
    btn.disabled = false;
    btn.textContent = "Sign In";
  }
});

btnResendVerification.addEventListener("click", async () => {
  const targetUser = unverifiedUserPending || auth.currentUser;
  if (!targetUser) {
    showAuthBanner(
      "Your session has expired. Please sign in once so we can resend the link.",
      "warning",
      false,
    );
    return;
  }

  btnResendVerification.disabled = true;
  const originalLabel = btnResendVerification.textContent;
  btnResendVerification.textContent = "Sending...";

  try {
    await targetUser.reload();
    if (targetUser.emailVerified) {
      const msg = "Your email is already verified! Click Sign In to continue.";
      showAuthBanner(msg, "success", false);
      showToast(msg, "success");
      return;
    }

    await sendEmailVerification(targetUser);
    const msg = `Verification email resent to ${targetUser.email}. Please check your Inbox and Spam/Junk folder.`;
    showAuthBanner(msg, "success", true);
    showToast(msg, "success");
  } catch (err) {
    console.error("Resend verification error:", err?.code, err?.message);
    if (err?.code === "auth/too-many-requests") {
      const msg =
        "Please wait a minute before requesting another verification email.";
      showAuthBanner(msg, "warning", true);
      showToast(msg, "alert");
    } else {
      const msg = mapAuthError(err);
      showAuthBanner(msg, "error", true);
      showToast(msg, "alert");
    }
  } finally {
    btnResendVerification.disabled = false;
    btnResendVerification.textContent = originalLabel;
  }
});

el("btn-forgot-password").addEventListener("click", () => {
  const errBox = el("reset-modal-error");
  if (errBox) {
    errBox.textContent = "";
    errBox.classList.add("hidden");
  }
  el("reset-email-input").value = el("login-email").value.trim();
  resetModal.classList.remove("hidden");
});
el("btn-close-reset-modal").addEventListener("click", () =>
  resetModal.classList.add("hidden"),
);
el("btn-cancel-reset").addEventListener("click", () =>
  resetModal.classList.add("hidden"),
);
resetModal.addEventListener("click", (e) => {
  if (e.target === resetModal) resetModal.classList.add("hidden");
});

el("reset-password-form").addEventListener("submit", async (e) => {
  e.preventDefault();
  const email = el("reset-email-input").value.trim();
  const errBox = el("reset-modal-error");
  const submitBtn = el("btn-reset-submit");

  if (errBox) {
    errBox.textContent = "";
    errBox.classList.add("hidden");
  }

  if (!email || !email.includes("@")) {
    if (errBox) {
      errBox.textContent = "Please enter a valid email address.";
      errBox.classList.remove("hidden");
    }
    return;
  }

  if (submitBtn) {
    submitBtn.disabled = true;
    submitBtn.textContent = "Sending...";
  }

  try {
    await sendPasswordResetEmail(auth, email);
    resetModal.classList.add("hidden");
    const msg = `Password reset link sent to ${email} (check Spam/Junk if not in Inbox).`;
    showAuthBanner(msg, "success");
    showToast(msg, "success");
  } catch (err) {
    console.error("Password reset error:", err?.code, err?.message);
    if (err?.code === "auth/user-not-found") {
      resetModal.classList.add("hidden");
      const msg =
        "If an Email/Password account exists for that address, a reset link has been sent.";
      showAuthBanner(msg, "success");
      showToast(msg, "info");
    } else if (errBox) {
      errBox.textContent = mapAuthError(err);
      errBox.classList.remove("hidden");
    }
  } finally {
    if (submitBtn) {
      submitBtn.disabled = false;
      submitBtn.textContent = "Send Reset Link";
    }
  }
});

el("btn-logout").addEventListener("click", async () => {
  unverifiedUserPending = null;
  await signOut(auth);
});

// =========================================================================
// 7. SECURE SUPER ADMIN LOGIN (Firebase Auth + Server admins/{uid} Allow-List)
// =========================================================================
async function checkIsSuperAdmin(uid) {
  if (!uid) return false;
  try {
    const snap = await getDoc(doc(db, "admins", uid));
    return snap.exists();
  } catch (_) {
    return false;
  }
}

el("btn-open-admin-auth").addEventListener("click", () => {
  el("admin-modal-error").classList.add("hidden");
  el("admin-auth-email").value = "";
  el("admin-auth-password").value = "";
  adminLoginModal.classList.remove("hidden");
});

el("btn-close-admin-modal").addEventListener("click", () =>
  adminLoginModal.classList.add("hidden"),
);
adminLoginModal.addEventListener("click", (e) => {
  if (e.target === adminLoginModal) adminLoginModal.classList.add("hidden");
});

el("admin-login-form").addEventListener("submit", async (e) => {
  e.preventDefault();
  const email = el("admin-auth-email").value.trim();
  const password = el("admin-auth-password").value;
  const errBox = el("admin-modal-error");
  const submitBtn = el("btn-admin-submit");
  errBox.classList.add("hidden");

  submitBtn.disabled = true;
  submitBtn.textContent = "Verifying...";

  try {
    const cred = await signInWithEmailAndPassword(auth, email, password);
    const allowed = await checkIsSuperAdmin(cred.user.uid);
    if (!allowed) {
      await signOut(auth);
      throw new Error(
        "Access denied: this account is not authorized as Super Admin.",
      );
    }
    adminLoginModal.classList.add("hidden");
  } catch (err) {
    errBox.textContent = err.message?.startsWith("Access denied")
      ? err.message
      : mapAuthError(err);
    errBox.classList.remove("hidden");
  } finally {
    submitBtn.disabled = false;
    submitBtn.textContent = "Sign In as Admin";
  }
});

function enterSuperAdminSection(user) {
  isSuperAdminSession = true;
  unverifiedUserPending = null;
  authSection.classList.add("hidden");
  portalSection.classList.add("hidden");
  adminSection.classList.remove("hidden");
  el("admin-user-email").textContent = user.email || "Super Admin";
  startAdminDoctorsListener();
  startIdleAutoLogout();
}

el("btn-exit-admin").addEventListener("click", async () => {
  await signOut(auth);
});

el("btn-admin-refresh").addEventListener("click", () => {
  renderAdminDoctorsTable();
  showToast("Practitioner queue refreshed.", "info");
});

function cleanupAdminListener() {
  if (adminDoctorsSub) {
    adminDoctorsSub();
    adminDoctorsSub = null;
  }
}

function startAdminDoctorsListener() {
  cleanupAdminListener();
  adminDoctorsSub = onSnapshot(
    collection(db, "doctors"),
    (snapshot) => {
      allDoctorsList = snapshot.docs.map((d) => ({ id: d.id, ...d.data() }));
      allDoctorsList.sort((a, b) => {
        const da = parseDate(a.createdAt)?.getTime() || 0;
        const dbTime = parseDate(b.createdAt)?.getTime() || 0;
        return dbTime - da;
      });
      renderAdminDoctorsTable();
    },
    (err) => {
      console.error("Admin doctors listener error:", err?.code, err?.message);
      showToast(
        "Could not load practitioner queue. Check Firestore rules.",
        "alert",
      );
    },
  );
}

el("admin-filter-pending").addEventListener("click", () =>
  switchAdminFilter("pending"),
);
el("admin-filter-verified").addEventListener("click", () =>
  switchAdminFilter("verified"),
);
el("admin-filter-all").addEventListener("click", () =>
  switchAdminFilter("all"),
);
el("admin-search").addEventListener("input", renderAdminDoctorsTable);

function switchAdminFilter(filter) {
  adminFilterMode = filter;
  [
    ["admin-filter-pending", "pending"],
    ["admin-filter-verified", "verified"],
    ["admin-filter-all", "all"],
  ].forEach(([id, key]) => {
    el(id)?.classList.toggle("active", key === filter);
  });
  closeDrawers();
  renderAdminDoctorsTable();
}

function renderAdminDoctorsTable() {
  const pendingCount = allDoctorsList.filter(
    (d) => (d.status || "Pending") === "Pending",
  ).length;
  const verifiedCount = allDoctorsList.filter(
    (d) => d.status === "Verified",
  ).length;
  const totalCount = allDoctorsList.length;

  el("admin-stat-pending").textContent = String(pendingCount);
  el("admin-stat-verified").textContent = String(verifiedCount);
  el("admin-stat-total").textContent = String(totalCount);

  if (el("admin-count-pending"))
    el("admin-count-pending").textContent = String(pendingCount);
  if (el("admin-count-verified"))
    el("admin-count-verified").textContent = String(verifiedCount);
  if (el("admin-count-all"))
    el("admin-count-all").textContent = String(totalCount);

  const search = el("admin-search").value.trim().toLowerCase();

  const filtered = allDoctorsList.filter((docItem) => {
    const st = docItem.status || "Pending";
    if (adminFilterMode === "pending" && st !== "Pending") return false;
    if (adminFilterMode === "verified" && st !== "Verified") return false;

    if (search) {
      const hay = [
        docItem.fullName,
        docItem.email,
        docItem.clinicName,
        docItem.doctorCode,
      ]
        .join(" ")
        .toLowerCase();
      if (!hay.includes(search)) return false;
    }
    return true;
  });

  const filterBadge = el("admin-table-filter-badge");
  if (filterBadge) {
    const labelMap = {
      pending: `Showing: Pending Only (${filtered.length})`,
      verified: `Showing: Verified Only (${filtered.length})`,
      all: `Showing: All Statuses (${filtered.length})`,
    };
    filterBadge.textContent = labelMap[adminFilterMode] || "Queue";
  }

  const tbody = el("admin-doctors-table-body");
  if (filtered.length === 0) {
    tbody.innerHTML = `
      <tr>
        <td colspan="5" class="py-10 text-center text-[var(--text-muted)] font-medium">
          No practitioners found in "${escapeHtml(adminFilterMode)}" view.
        </td>
      </tr>`;
    return;
  }

  tbody.innerHTML = filtered
    .map((d) => {
      const st = d.status || "Pending";
      const badgeClass =
        st === "Verified"
          ? "badge-verified"
          : st === "Pending"
            ? "badge-pending"
            : "badge-high";

      return `
        <tr>
          <td>
            <div class="font-bold">${escapeHtml(d.fullName || "Practitioner")}</div>
            <div class="text-[11px] text-[var(--text-muted)] font-mono">${escapeHtml(d.email || "")}</div>
          </td>
          <td class="font-medium">${escapeHtml(d.clinicName || "--")}</td>
          <td><span class="badge-clinical badge-pink font-mono">${escapeHtml(d.doctorCode || "--")}</span></td>
          <td><span class="badge-clinical ${badgeClass}">${escapeHtml(st)}</span></td>
          <td class="text-right space-x-1.5 whitespace-nowrap">
            ${
              st !== "Verified"
                ? `<button type="button" data-admin-verify="${escapeHtml(d.id)}" data-doc-name="${escapeHtml(d.fullName)}" class="btn-clinical-success">Approve</button>
                   <button type="button" data-admin-reject="${escapeHtml(d.id)}" data-doc-name="${escapeHtml(d.fullName)}" class="btn-clinical-danger">Reject</button>`
                : `<button type="button" data-admin-suspend="${escapeHtml(d.id)}" data-doc-name="${escapeHtml(d.fullName)}" class="btn-clinical-danger">Suspend</button>`
            }
          </td>
        </tr>`;
    })
    .join("");

  tbody.querySelectorAll("[data-admin-verify]").forEach((btn) => {
    btn.addEventListener("click", async () => {
      const docId = btn.dataset.adminVerify;
      const name = btn.dataset.docName;
      const ok = await showConfirmDialog(
        "Approve Practitioner?",
        `Grant Verified access to ${name}? They will be able to link patients and triage alerts.`,
      );
      if (!ok) return;
      btn.disabled = true;
      try {
        await updateDoc(doc(db, "doctors", docId), {
          status: "Verified",
          verifiedAt: new Date().toISOString(),
        });
        await writeAuditLog("ADMIN_VERIFY_DOCTOR", docId, name);
        showToast(`${name} approved and verified.`, "success");
      } catch (_) {
        showToast("Verification update failed.", "alert");
        btn.disabled = false;
      }
    });
  });

  tbody.querySelectorAll("[data-admin-reject]").forEach((btn) => {
    btn.addEventListener("click", async () => {
      const docId = btn.dataset.adminReject;
      const name = btn.dataset.docName;
      const ok = await showConfirmDialog(
        "Reject Registration?",
        `Reject the registration request for ${name}?`,
      );
      if (!ok) return;
      btn.disabled = true;
      try {
        await updateDoc(doc(db, "doctors", docId), {
          status: "Rejected",
          rejectedAt: new Date().toISOString(),
        });
        await writeAuditLog("ADMIN_REJECT_DOCTOR", docId, name);
        showToast(`Registration rejected for ${name}.`, "info");
      } catch (_) {
        showToast("Action failed.", "alert");
        btn.disabled = false;
      }
    });
  });

  tbody.querySelectorAll("[data-admin-suspend]").forEach((btn) => {
    btn.addEventListener("click", async () => {
      const docId = btn.dataset.adminSuspend;
      const name = btn.dataset.docName;
      const ok = await showConfirmDialog(
        "Suspend Access?",
        `Immediately revoke portal access for ${name}?`,
      );
      if (!ok) return;
      btn.disabled = true;
      try {
        await updateDoc(doc(db, "doctors", docId), {
          status: "Suspended",
          suspendedAt: new Date().toISOString(),
        });
        await writeAuditLog("ADMIN_SUSPEND_DOCTOR", docId, name);
        showToast(`Access suspended for ${name}.`, "info");
      } catch (_) {
        showToast("Action failed.", "alert");
        btn.disabled = false;
      }
    });
  });
}

// =========================================================================
// 8. AUTH STATE OBSERVER (with Self-Healing doctors/{uid} Provisioning)
// =========================================================================
onAuthStateChanged(auth, async (user) => {
  cleanupPortalListeners();
  cleanupAdminListener();
  closeDrawers();

  if (!user) {
    currentDoctor = null;
    isSuperAdminSession = false;
    unverifiedUserPending = null;
    wipeSensitiveDom();
    authSection.classList.remove("hidden");
    portalSection.classList.add("hidden");
    adminSection.classList.add("hidden");
    return;
  }

  if (isRegistering) {
    unverifiedUserPending = user;
    return;
  }

  const isAdmin = await checkIsSuperAdmin(user.uid);
  if (isAdmin) {
    enterSuperAdminSection(user);
    return;
  }

  try {
    await user.reload();
  } catch (_) {}

  if (!user.emailVerified) {
    unverifiedUserPending = user;
    currentDoctor = null;
    portalSection.classList.add("hidden");
    adminSection.classList.add("hidden");
    authSection.classList.remove("hidden");
    showAuthBanner(
      `Your email (${user.email}) is not verified yet. Please verify your inbox or click below to resend.`,
      "warning",
      true,
    );
    return;
  }

  try {
    const docRef = doc(db, "doctors", user.uid);
    let docSnap = await getDoc(docRef);

    if (!docSnap.exists()) {
      const doctorCode = makeRandomDoctorCode();
      const autoProfile = {
        doctorId: user.uid,
        fullName: user.displayName || (user.email || "Doctor").split("@")[0],
        email: user.email || "",
        clinicName: "Pending Setup",
        doctorCode,
        role: "doctor",
        status: "Pending",
        createdAt: new Date().toISOString(),
      };
      await setDoc(docRef, autoProfile);
      showAuthBanner(
        `Your account (${user.email}) has been added to the Super Admin review queue! Doctor Code: ${doctorCode}. Status: Pending approval.`,
        "warning",
      );
      await signOut(auth);
      return;
    }

    const docData = docSnap.data();
    if (docData.status !== "Verified") {
      showAuthBanner(
        `Account status: ${docData.status || "Pending"}. Super Admin approval is required prior to access.`,
        "warning",
      );
      await signOut(auth);
      return;
    }

    unverifiedUserPending = null;
    currentDoctor = { id: docSnap.id, ...docData };
    enterVerifiedPortal();
  } catch (err) {
    console.error("Doctor profile check error:", err?.code, err?.message);
    showAuthBanner(mapAuthError(err));
    await signOut(auth);
  }
});

function enterVerifiedPortal() {
  hideAuthBanner();
  isSuperAdminSession = false;
  authSection.classList.add("hidden");
  adminSection.classList.add("hidden");
  portalSection.classList.remove("hidden");

  el("nav-doctor-name").textContent = currentDoctor.fullName || "Practitioner";
  el("nav-clinic-name").textContent = currentDoctor.clinicName || "Clinic";
  el("nav-doctor-code").textContent = currentDoctor.doctorCode || "DR-CODE";
  el("nav-doctor-avatar").textContent = getInitials(currentDoctor.fullName);

  switchPortalTab("patients");
  startIdleAutoLogout();
  startLinkedPatientsListener();
  startAlertsInboxListener();
}

function cleanupPortalListeners() {
  if (linkedPatientsSub) {
    linkedPatientsSub();
    linkedPatientsSub = null;
  }
  if (alertsSub) {
    alertsSub();
    alertsSub = null;
  }
  stopIdleAutoLogout();
}

// =========================================================================
// 9. Date.now()-BASED IDLE AUTO-LOGOUT (15 MINUTES)
// =========================================================================
function markActivity() {
  lastActivityAt = Date.now();
}

async function checkIdleTimeout() {
  const elapsed = Date.now() - lastActivityAt;
  const remainingSec = Math.max(0, Math.ceil((IDLE_LIMIT_MS - elapsed) / 1000));
  const mins = String(Math.floor(remainingSec / 60)).padStart(2, "0");
  const secs = String(remainingSec % 60).padStart(2, "0");
  const label = el("idle-countdown-label");
  if (label) label.textContent = `IDLE ${mins}:${secs}`;

  if (elapsed >= IDLE_LIMIT_MS && auth.currentUser) {
    stopIdleAutoLogout();
    await signOut(auth);
    showToast(
      "Signed out automatically after 15 minutes of inactivity.",
      "alert",
    );
  }
}

function startIdleAutoLogout() {
  stopIdleAutoLogout();
  markActivity();
  ["mousemove", "mousedown", "keydown", "touchstart", "scroll"].forEach((ev) =>
    window.addEventListener(ev, markActivity, { passive: true }),
  );
  document.addEventListener("visibilitychange", checkIdleTimeout);
  idleIntervalId = setInterval(checkIdleTimeout, 1000);
}

function stopIdleAutoLogout() {
  if (idleIntervalId) {
    clearInterval(idleIntervalId);
    idleIntervalId = null;
  }
  ["mousemove", "mousedown", "keydown", "touchstart", "scroll"].forEach((ev) =>
    window.removeEventListener(ev, markActivity),
  );
  document.removeEventListener("visibilitychange", checkIdleTimeout);
}

// =========================================================================
// 10. NAVIGATION & QR MODAL
// =========================================================================
function switchPortalTab(tab) {
  closeDrawers();
  viewPatients.classList.toggle("hidden", tab !== "patients");
  viewPatientDetail.classList.toggle("hidden", tab !== "detail");
  viewAlerts.classList.toggle("hidden", tab !== "alerts");

  navTabPatients.classList.toggle(
    "active",
    tab === "patients" || tab === "detail",
  );
  navTabAlerts.classList.toggle("active", tab === "alerts");

  if (tab === "patients") {
    el("topbar-title").textContent = "Linked Patients";
    el("topbar-subtitle").textContent =
      "Real-time consented patient monitoring";
  } else if (tab === "detail") {
    el("topbar-title").textContent = "Patient Clinical Record";
    el("topbar-subtitle").textContent =
      "Read-only longitudinal vitals & adherence";
  } else if (tab === "alerts") {
    el("topbar-title").textContent = "High-Risk Alerts";
    el("topbar-subtitle").textContent = "Acute reading triage & review notes";
  }
}

navTabPatients.addEventListener("click", () => switchPortalTab("patients"));
navTabAlerts.addEventListener("click", () => switchPortalTab("alerts"));
el("btn-rail-view-alerts")?.addEventListener("click", () =>
  switchPortalTab("alerts"),
);
el("btn-back-to-patients").addEventListener("click", () =>
  switchPortalTab("patients"),
);

function openQrModal() {
  closeDrawers();
  const code = currentDoctor?.doctorCode || "";
  el("qr-modal-code").textContent = code;
  const container = el("qr-code-container");
  container.innerHTML = "";
  if (code && window.QRCode) {
    new window.QRCode(container, {
      text: code,
      width: 170,
      height: 170,
      colorDark: "#17105c",
      colorLight: "#ffffff",
    });
  }
  qrModal.classList.remove("hidden");
}

el("btn-open-qr").addEventListener("click", openQrModal);
el("btn-open-qr-sidebar")?.addEventListener("click", openQrModal);
el("btn-close-qr").addEventListener("click", () =>
  qrModal.classList.add("hidden"),
);
qrModal.addEventListener("click", (e) => {
  if (e.target === qrModal) qrModal.classList.add("hidden");
});

el("btn-copy-code").addEventListener("click", async () => {
  const code = currentDoctor?.doctorCode || "";
  try {
    await navigator.clipboard.writeText(code);
    showToast(`Doctor Code ${code} copied.`, "success");
  } catch (_) {
    showToast(`Doctor Code: ${code}`);
  }
});

// =========================================================================
// 11. LINKED PATIENTS REGISTRY
// =========================================================================
function startLinkedPatientsListener() {
  const q = query(
    collection(db, "users"),
    where("linkedDoctorId", "==", currentDoctor.id),
    where("doctorShareConsent", "==", true),
  );

  linkedPatientsSub = onSnapshot(
    q,
    async (snapshot) => {
      const activePatients = snapshot.docs.map((d) => ({
        uid: d.id,
        ...d.data(),
      }));

      const enriched = await Promise.all(
        activePatients.map(async (patient) => {
          const { hasHtn, hasDm } = getConditionFlags(patient);
          let latestRecord = null;
          try {
            const recSnap = await getDocs(
              query(
                collection(db, "users", patient.uid, "health_records"),
                orderBy("recordTime", "desc"),
                limit(10),
              ),
            );
            const recs = recSnap.docs.map((rd) => ({
              id: rd.id,
              ...rd.data(),
            }));
            latestRecord =
              recs.find((r) => {
                const hasBp = r.systolic != null && r.diastolic != null;
                const hasGlu = r.glucoseValue != null;
                if (hasHtn && hasDm) return hasBp || hasGlu;
                if (hasHtn) return hasBp;
                if (hasDm) return hasGlu;
                return false;
              }) || null;
          } catch (_) {}

          const assessment = evaluateClinicalRisk(latestRecord, hasHtn, hasDm);
          return { patient, latestRecord, assessment };
        }),
      );

      linkedPatientsData = enriched;
      const nowStr = new Date().toLocaleTimeString("en-MY", {
        hour: "numeric",
        minute: "2-digit",
        hour12: true,
      });
      const pill = el("topbar-updated-pill");
      if (pill) pill.textContent = `Updated ${nowStr}`;
      renderPatientsDashboard();
    },
    () => {
      showToast("Unable to query linked patients. Check permissions.", "alert");
    },
  );
}

el("patient-search").addEventListener("input", renderPatientsDashboard);
el("filter-risk").addEventListener("change", renderPatientsDashboard);
el("filter-condition").addEventListener("change", renderPatientsDashboard);

function renderPatientsDashboard() {
  const search = el("patient-search").value.trim().toLowerCase();
  const riskFilter = el("filter-risk").value;
  const condFilter = el("filter-condition").value;

  let highCount = 0;
  let modCount = 0;
  for (const item of linkedPatientsData) {
    if (item.assessment.combinedRisk === "HIGH") highCount++;
    else if (item.assessment.combinedRisk === "MODERATE") modCount++;
  }

  el("stat-total-patients").textContent = String(linkedPatientsData.length);
  el("stat-high-risk").textContent = String(highCount);
  el("stat-mod-risk").textContent = String(modCount);

  const filtered = linkedPatientsData.filter(({ patient, assessment }) => {
    const { label } = getConditionFlags(patient);
    const name = (patient.userName || "").toLowerCase();
    const email = (patient.userEmail || "").toLowerCase();

    if (search && !name.includes(search) && !email.includes(search))
      return false;
    if (riskFilter !== "ALL" && assessment.combinedRisk !== riskFilter)
      return false;
    if (condFilter !== "ALL") {
      if (condFilter === "Both" && label !== "Comorbid (Both)") return false;
      if (condFilter !== "Both" && label !== condFilter) return false;
    }
    return true;
  });

  const tbody = el("patients-table-body");
  if (filtered.length === 0) {
    tbody.innerHTML = `
      <tr>
        <td colspan="6" class="py-10 text-center text-[var(--text-muted)] font-medium">
          ${
            linkedPatientsData.length === 0
              ? "No linked patients yet. Share your Doctor Code or QR code to connect patients."
              : "No patient records match your current filters."
          }
        </td>
      </tr>`;
    return;
  }

  tbody.innerHTML = filtered
    .map(({ patient, latestRecord, assessment }) => {
      const { hasHtn, hasDm, label } = getConditionFlags(patient);
      const age = computeAgeFromPatient(patient);
      const bmi = computeBmiFromPatient(patient);
      const lastDate = latestRecord
        ? formatDateTime(latestRecord.recordTime)
        : "No vitals logged";

      const subTags = [];
      if (hasHtn && patient.hypertensionStage)
        subTags.push(patient.hypertensionStage);
      if (hasDm && patient.diabetesType) subTags.push(patient.diabetesType);

      return `
        <tr>
          <td>
            <div class="font-bold">${escapeHtml(patient.userName || "Patient")}</div>
            <div class="text-[11px] font-mono text-[var(--text-muted)]">${escapeHtml(patient.userEmail || "")}</div>
          </td>
          <td>${renderTrafficLightHtml(assessment.combinedRisk)}</td>
          <td>
            <div class="font-semibold">${escapeHtml(label)}</div>
            <div class="text-[11px] text-[var(--text-muted)]">${escapeHtml(subTags.join(" • "))}</div>
          </td>
          <td class="font-mono text-xs">${escapeHtml(age)}y &bull; BMI ${escapeHtml(bmi)}</td>
          <td class="font-mono text-xs text-[var(--text-muted)]">${escapeHtml(lastDate)}</td>
          <td class="text-right whitespace-nowrap">
            <button type="button" data-open-patient="${escapeHtml(patient.uid)}" class="btn-clinical-secondary text-xs">
              View Chart &rarr;
            </button>
          </td>
        </tr>`;
    })
    .join("");

  tbody.querySelectorAll("[data-open-patient]").forEach((btn) => {
    btn.addEventListener("click", () =>
      openPatientDetail(btn.dataset.openPatient),
    );
  });
}

// =========================================================================
// 12. READ-ONLY PATIENT CHART (30D DEFAULT + ON-DEMAND ALL + PAGINATION)
// =========================================================================
function filterRecordsByActiveConditions(rawRecords, hasHtn, hasDm) {
  return rawRecords.filter((r) => {
    const hasBp = r.systolic != null && r.diastolic != null;
    const hasGlu = r.glucoseValue != null;
    if (hasHtn && hasDm) return hasBp || hasGlu;
    if (hasHtn) return hasBp;
    if (hasDm) return hasGlu;
    return false;
  });
}

function getDetailRangeLabel(range) {
  switch (range) {
    case "7d":
      return "Last 7 Days";
    case "30d":
      return "Last 30 Days";
    case "90d":
      return "Last 90 Days";
    case "all":
    default:
      return "All Time";
  }
}

function getFilteredDetailData() {
  if (!selectedPatientDetail) {
    return { filteredRecords: [], filteredAdherence: [] };
  }
  const { records, adherenceLogs } = selectedPatientDetail;
  if (detailRangeFilter === "all") {
    return { filteredRecords: records, filteredAdherence: adherenceLogs };
  }

  const days =
    detailRangeFilter === "7d" ? 7 : detailRangeFilter === "30d" ? 30 : 90;
  const cutoffMs = Date.now() - days * 24 * 60 * 60 * 1000;

  const filteredRecords = records.filter((r) => {
    const dt = parseDate(r.recordTime);
    return dt ? dt.getTime() >= cutoffMs : false;
  });

  const filteredAdherence = adherenceLogs.filter((l) => {
    const dt = parseDate(l.scheduledDate);
    return dt ? dt.getTime() >= cutoffMs : false;
  });

  return { filteredRecords, filteredAdherence };
}

function updateDetailRangeButtons() {
  document.querySelectorAll("[data-detail-range]").forEach((btn) => {
    btn.classList.toggle(
      "active",
      btn.dataset.detailRange === detailRangeFilter,
    );
  });
}

document.querySelectorAll("[data-detail-range]").forEach((btn) => {
  btn.addEventListener("click", async () => {
    if (!selectedPatientDetail) return;
    const nextRange = btn.dataset.detailRange;
    if (nextRange === detailRangeFilter) return;

    detailRangeFilter = nextRange;
    detailVisibleLimit = 25;
    updateDetailRangeButtons();

    if (nextRange === "all" && !detailHasLoadedAllHistory) {
      await loadFullHistoryForSelectedPatient();
    } else {
      renderPatientDetailView();
    }
  });
});

el("btn-load-more-readings")?.addEventListener("click", () => {
  detailVisibleLimit += 25;
  renderPatientDetailView();
});

async function loadFullHistoryForSelectedPatient() {
  if (!selectedPatientDetail) return;
  const { patient } = selectedPatientDetail;
  const { hasHtn, hasDm } = getConditionFlags(patient);

  const subEl = el("detail-readings-subtitle");
  if (subEl) subEl.textContent = "Loading full history from Firestore...";

  try {
    const [recSnap, logSnap] = await Promise.all([
      getDocs(
        query(
          collection(db, "users", patient.uid, "health_records"),
          orderBy("recordTime", "asc"),
        ),
      ),
      getDocs(collection(db, "users", patient.uid, "adherence_logs")),
    ]);

    const rawRecords = recSnap.docs.map((d) => ({ id: d.id, ...d.data() }));
    selectedPatientDetail.records = filterRecordsByActiveConditions(
      rawRecords,
      hasHtn,
      hasDm,
    );
    selectedPatientDetail.adherenceLogs = logSnap.docs.map((d) => ({
      id: d.id,
      ...d.data(),
    }));
    detailHasLoadedAllHistory = true;
    renderPatientDetailView();
  } catch (_) {
    showToast("Could not load full history.", "alert");
    detailRangeFilter = "90d";
    updateDetailRangeButtons();
    renderPatientDetailView();
  }
}

async function openPatientDetail(patientId) {
  switchPortalTab("detail");
  detailRangeFilter = "30d";
  detailVisibleLimit = 25;
  detailHasLoadedAllHistory = false;
  updateDetailRangeButtons();

  el("detail-profile-card").innerHTML =
    '<div class="flex items-center gap-2 text-xs text-[var(--text-muted)] py-4"><span class="spinner"></span><span>Loading recent 90-day clinical record...</span></div>';

  try {
    const pSnap = await getDoc(doc(db, "users", patientId));
    if (!pSnap.exists()) {
      showToast("Patient record unavailable or unlinked.", "alert");
      switchPortalTab("patients");
      return;
    }

    const patient = { uid: pSnap.id, ...pSnap.data() };
    if (
      patient.linkedDoctorId !== currentDoctor.id ||
      !patient.doctorShareConsent
    ) {
      showToast("Patient sharing permission is no longer active.", "alert");
      switchPortalTab("patients");
      return;
    }

    const { hasHtn, hasDm } = getConditionFlags(patient);
    const ninetyDaysAgoIso = new Date(
      Date.now() - 90 * 24 * 60 * 60 * 1000,
    ).toISOString();

    const [recSnap, medSnap, logSnap] = await Promise.all([
      getDocs(
        query(
          collection(db, "users", patientId, "health_records"),
          where("recordTime", ">=", ninetyDaysAgoIso),
          orderBy("recordTime", "asc"),
        ),
      ),
      getDocs(collection(db, "users", patientId, "medications")),
      getDocs(
        query(
          collection(db, "users", patientId, "adherence_logs"),
          where("scheduledDate", ">=", ninetyDaysAgoIso),
        ),
      ),
    ]);

    const rawRecords = recSnap.docs.map((d) => ({ id: d.id, ...d.data() }));
    const records = filterRecordsByActiveConditions(rawRecords, hasHtn, hasDm);

    const medications = medSnap.docs
      .map((d) => ({ id: d.id, ...d.data() }))
      .filter((m) => m.isActive === true)
      .filter((m) => {
        if (m.medCondition === "Hypertension") return hasHtn;
        if (m.medCondition === "Diabetes") return hasDm;
        return hasHtn || hasDm;
      });

    const adherenceLogs = logSnap.docs.map((d) => ({ id: d.id, ...d.data() }));
    const latestRecord =
      records.length > 0 ? records[records.length - 1] : null;
    const latestAssessment = evaluateClinicalRisk(latestRecord, hasHtn, hasDm);

    selectedPatientDetail = {
      patient,
      records,
      medications,
      adherenceLogs,
      assessment: latestAssessment,
    };

    writeAuditLog("VIEW_PATIENT_CHART", patientId, patient.userName || "");
    renderPatientDetailView();
  } catch (err) {
    console.error("Open patient detail error:", err?.code, err?.message);
    showToast("Failed to load patient records.", "alert");
    switchPortalTab("patients");
  }
}

function renderPatientDetailView() {
  const { patient, medications, assessment } = selectedPatientDetail;
  const { hasHtn, hasDm, label } = getConditionFlags(patient);
  const { filteredRecords, filteredAdherence } = getFilteredDetailData();
  const rangeLabel = getDetailRangeLabel(detailRangeFilter);

  const age = computeAgeFromPatient(patient);
  const bmi = computeBmiFromPatient(patient);
  const emergencyContacts = getPatientEmergencyContacts(patient);

  const contactsHtml =
    emergencyContacts.length === 0
      ? `<span class="text-xs text-[var(--text-muted)]">No emergency contacts provided.</span>`
      : `<div class="flex flex-wrap gap-2.5">
          ${emergencyContacts
            .map(
              (c) => `
            <div class="px-3.5 py-2 rounded-xl flex items-center gap-3" style="background: var(--status-success-bg); border: 1px solid var(--status-success-border);">
              <div class="min-w-0">
                <div class="flex items-center gap-1.5">
                  <span class="text-xs font-bold" style="color: var(--status-success-text);">${escapeHtml(c.name)}</span>
                  ${c.relationship ? `<span class="text-[11px] opacity-80" style="color: var(--status-success-text);">&bull; ${escapeHtml(c.relationship)}</span>` : ""}
                  ${c.isPrimary && emergencyContacts.length > 1 ? `<span class="px-1.5 py-0.2 rounded text-[9px] font-black uppercase bg-white/25" style="color: var(--status-success-text);">Primary</span>` : ""}
                </div>
                <span class="font-mono font-black text-xs block mt-0.5" style="color: var(--status-success-text);">${escapeHtml(c.phone || "--")}</span>
              </div>
            </div>`,
            )
            .join("")}
        </div>`;

  el("detail-profile-card").innerHTML = `
    <div class="space-y-4">
      <div>
        <div class="flex flex-wrap items-center gap-2.5">
          <h2 class="text-lg font-black">${escapeHtml(patient.userName)}</h2>
          ${renderTrafficLightHtml(assessment.combinedRisk)}
          <span class="badge-clinical badge-pink">${escapeHtml(label)}</span>
        </div>
        <div class="flex flex-wrap gap-x-5 gap-y-1.5 mt-2 text-xs text-[var(--text-secondary)]">
          <span>Email: <strong class="font-mono">${escapeHtml(patient.userEmail)}</strong></span>
          <span>DOB: <strong class="font-mono">${escapeHtml(formatShortDate(patient.dateOfBirth))}</strong> (${escapeHtml(age)}y)</span>
          <span>Gender: <strong>${escapeHtml(patient.userGender || "--")}</strong></span>
          <span>BMI: <strong class="font-mono">${escapeHtml(bmi)}</strong> (${escapeHtml(patient.userWeight ?? "--")} kg / ${escapeHtml(patient.userHeight ?? "--")} cm)</span>
        </div>
      </div>

      <div class="pt-3 border-t border-[var(--border-subtle)] space-y-2">
        <span class="text-[10.5px] font-bold uppercase tracking-wider text-[var(--text-muted)] block">
          Emergency Contacts (${emergencyContacts.length})
        </span>
        ${contactsHtml}
      </div>
    </div>`;

  el("detail-bp-chart-card").classList.toggle("hidden", !hasHtn);
  el("detail-glucose-chart-card").classList.toggle("hidden", !hasDm);

  renderDetailCharts(filteredRecords, hasHtn, hasDm);

  let lowCnt = 0,
    modCnt = 0,
    highCnt = 0;
  filteredRecords.forEach((r) => {
    const a = evaluateClinicalRisk(r, hasHtn, hasDm);
    if (a.combinedRisk === "HIGH") highCnt++;
    else if (a.combinedRisk === "MODERATE") modCnt++;
    else if (a.combinedRisk === "LOW") lowCnt++;
  });

  el("detail-risk-insights").innerHTML = `
    <div class="flex items-center justify-between pb-3 mb-3 border-b border-[var(--border-subtle)]">
      <h3 class="text-sm font-black section-title-pink">Risk Distribution (${escapeHtml(rangeLabel)})</h3>
      <span class="badge-clinical badge-pink font-mono">${filteredRecords.length} evaluations</span>
    </div>
    <div class="grid grid-cols-3 gap-2.5 mb-3 text-center">
      <div class="p-3 rounded-xl" style="background: var(--status-success-bg); border: 1px solid var(--status-success-border);">
        <span class="text-[10px] font-bold uppercase" style="color: var(--status-success-text);">Low</span>
        <p class="text-2xl font-mono font-black" style="color: var(--status-success-text);">${lowCnt}</p>
      </div>
      <div class="p-3 rounded-xl" style="background: var(--status-warning-bg); border: 1px solid var(--status-warning-border);">
        <span class="text-[10px] font-bold uppercase" style="color: var(--status-warning-text);">Moderate</span>
        <p class="text-2xl font-mono font-black" style="color: var(--status-warning-text);">${modCnt}</p>
      </div>
      <div class="p-3 rounded-xl" style="background: var(--status-danger-bg); border: 1px solid var(--status-danger-border);">
        <span class="text-[10px] font-bold uppercase" style="color: var(--status-danger-text);">High</span>
        <p class="text-2xl font-mono font-black" style="color: var(--status-danger-text);">${highCnt}</p>
      </div>
    </div>
    <div class="p-3 rounded-xl bg-[var(--surface-subtle)] border border-[var(--border-subtle)] text-xs space-y-1">
      ${hasHtn ? `<p><span class="text-[var(--text-muted)]">Hypertension CPG:</span> <strong>${escapeHtml(assessment.bpDiagnosis)}</strong></p>` : ""}
      ${hasDm ? `<p><span class="text-[var(--text-muted)]">T2DM CPG:</span> <strong>${escapeHtml(assessment.glucoseDiagnosis)}</strong></p>` : ""}
      <p class="text-[var(--text-muted)] pt-1 border-t border-[var(--border-subtle)]">${escapeHtml(assessment.clinicalSummary)}</p>
    </div>`;

  let taken = 0,
    missed = 0,
    skipped = 0;
  filteredAdherence.forEach((l) => {
    if (l.status === "Taken") taken++;
    else if (l.status === "Missed") missed++;
    else if (l.status === "Skipped") skipped++;
  });
  const totalDoses = taken + missed + skipped;
  const adhPct = totalDoses > 0 ? Math.round((taken / totalDoses) * 100) : 100;

  el("detail-medications").innerHTML = `
    <div class="flex items-center justify-between pb-3 mb-3 border-b border-[var(--border-subtle)]">
      <h3 class="text-sm font-black section-title-pink">Medications (${escapeHtml(rangeLabel)} Adherence)</h3>
      <span class="badge-clinical badge-low font-mono">${adhPct}% (${taken}/${totalDoses || 0})</span>
    </div>
    <div class="space-y-2 max-h-56 overflow-y-auto">
      ${
        medications.length === 0
          ? '<p class="text-xs text-[var(--text-muted)] py-4 text-center">No active medications listed.</p>'
          : medications
              .map(
                (m) => `
          <div class="p-3 rounded-xl bg-[var(--surface-subtle)] border border-[var(--border-subtle)] flex items-center justify-between gap-2 text-xs">
            <div>
              <span class="font-bold">${escapeHtml(m.medName)}</span>
              <span class="font-mono text-[var(--text-secondary)]"> ${escapeHtml(m.medDosage)}${escapeHtml(m.medDosageUnit)}${m.amountPerDose ? ` &bull; ${escapeHtml(m.amountPerDose)}/dose` : ""}</span>
              <p class="text-[11px] text-[var(--text-muted)] mt-0.5">${escapeHtml(m.medCondition)} &bull; ${escapeHtml(m.medFrequency)} @ ${escapeHtml(formatMedSchedule(m))}</p>
            </div>
            <span class="badge-clinical badge-info">${escapeHtml(m.medType || "Oral")}</span>
          </div>`,
              )
              .join("")
      }
    </div>`;

  const newestFirst = [...filteredRecords].reverse();
  const visibleRows = newestFirst.slice(0, detailVisibleLimit);
  const remaining = newestFirst.length - visibleRows.length;

  el("detail-readings-count").textContent = `${newestFirst.length} records`;
  const subEl = el("detail-readings-subtitle");
  if (subEl) {
    subEl.textContent =
      newestFirst.length > visibleRows.length
        ? `${rangeLabel} • Showing newest ${visibleRows.length} of ${newestFirst.length}`
        : `${rangeLabel}`;
  }

  el("detail-readings-body").innerHTML =
    visibleRows.length === 0
      ? `<tr><td colspan="6" class="py-8 text-center text-[var(--text-muted)]">No readings recorded in ${escapeHtml(rangeLabel.toLowerCase())}.</td></tr>`
      : visibleRows
          .map((r) => {
            const a = evaluateClinicalRisk(r, hasHtn, hasDm);
            return `
              <tr>
                <td class="font-mono font-medium">${escapeHtml(formatDateTime(r.recordTime))}</td>
                <td class="text-xs text-[var(--text-muted)]">${escapeHtml(r.period || "--")}</td>
                <td class="font-mono font-bold">${hasHtn && r.systolic != null ? `${escapeHtml(r.systolic)}/${escapeHtml(r.diastolic)}` : "--"}</td>
                <td class="font-mono font-bold">${hasDm && r.glucoseValue != null ? `${escapeHtml(r.glucoseValue)} mmol/L` : "--"}</td>
                <td class="text-xs text-[var(--text-muted)]">${hasDm && r.glucoseType ? escapeHtml(r.glucoseType) : "--"}</td>
                <td>${renderTrafficLightHtml(a.combinedRisk)}</td>
              </tr>`;
          })
          .join("");

  const footer = el("detail-readings-footer");
  const loadMoreBtn = el("btn-load-more-readings");
  if (footer && loadMoreBtn) {
    if (remaining > 0) {
      footer.classList.remove("hidden");
      loadMoreBtn.textContent = `Show ${Math.min(25, remaining)} More Readings (${remaining} remaining)`;
    } else {
      footer.classList.add("hidden");
    }
  }
}

function renderDetailCharts(records, hasHtn, hasDm) {
  Object.keys(chartInstances).forEach((k) => {
    if (chartInstances[k]) {
      chartInstances[k].destroy();
      chartInstances[k] = null;
    }
  });

  const isDark = document.documentElement.getAttribute("data-theme") === "dark";
  const gridColor = isDark ? "#251e5e" : "#e6e8f0";
  const tickColor = isDark ? "#a9a4cc" : "#6e6b8a";

  const chartOptions = {
    responsive: true,
    maintainAspectRatio: false,
    plugins: {
      legend: {
        position: "top",
        labels: {
          boxWidth: 10,
          color: tickColor,
          font: { size: 11, family: "Inter" },
        },
      },
    },
    scales: {
      x: {
        grid: { color: gridColor },
        ticks: { color: tickColor, font: { size: 10 } },
      },
      y: {
        grid: { color: gridColor },
        ticks: {
          color: tickColor,
          font: { size: 10, family: "JetBrains Mono" },
        },
      },
    },
  };

  if (hasHtn) {
    const bpRecs = records.filter(
      (r) => r.systolic != null && r.diastolic != null,
    );
    const systolicColor = isDark ? "#f46aa3" : "#e83b83";
    const diastolicColor = isDark ? "#c4bfe6" : "#17105c";
    const limitColor = isDark ? "#ff949a" : "#e7474f";
    chartInstances.bp = new window.Chart(el("chart-bp"), {
      type: "line",
      data: {
        labels: bpRecs.map((r) => formatShortDate(r.recordTime)),
        datasets: [
          {
            label: "Systolic (mmHg)",
            data: bpRecs.map((r) => r.systolic),
            borderColor: systolicColor,
            backgroundColor: systolicColor,
            borderWidth: 2,
            pointRadius: 3,
            tension: 0.2,
          },
          {
            label: "Diastolic (mmHg)",
            data: bpRecs.map((r) => r.diastolic),
            borderColor: diastolicColor,
            backgroundColor: diastolicColor,
            borderWidth: 2,
            pointRadius: 3,
            tension: 0.2,
          },
          {
            label: "140 Limit",
            data: bpRecs.map(() => 140),
            borderColor: limitColor,
            borderDash: [4, 4],
            pointRadius: 0,
            borderWidth: 1.2,
          },
        ],
      },
      options: {
        ...chartOptions,
        scales: {
          ...chartOptions.scales,
          y: { ...chartOptions.scales.y, suggestedMin: 40, suggestedMax: 180 },
        },
      },
    });
  }

  if (hasDm) {
    const gluRecs = records.filter((r) => r.glucoseValue != null);
    const glucoseLineColor = isDark ? "#c4bfe6" : "#17105c";
    const beforeMealColor = isDark ? "#f46aa3" : "#e83b83";
    const postMealColor = isDark ? "#b86ef0" : "#7620b5";
    const limitColor = isDark ? "#ff949a" : "#e7474f";
    const pointColors = gluRecs.map((r) =>
      r.glucoseType === "Before meal" || r.glucoseType === "Fasting"
        ? beforeMealColor
        : postMealColor,
    );

    chartInstances.glucose = new window.Chart(el("chart-glucose"), {
      type: "line",
      data: {
        labels: gluRecs.map(
          (r) =>
            `${formatShortDate(r.recordTime)} (${r.glucoseType || "Before meal"})`,
        ),
        datasets: [
          {
            label: "Glucose (mmol/L)",
            data: gluRecs.map((r) => r.glucoseValue),
            borderColor: glucoseLineColor,
            pointBackgroundColor: pointColors,
            pointBorderColor: pointColors,
            pointRadius: 4,
            borderWidth: 1.8,
            tension: 0.2,
          },
          {
            label: "7.0 Before-meal Ref",
            data: gluRecs.map(() => 7.0),
            borderColor: limitColor,
            borderDash: [4, 4],
            pointRadius: 0,
            borderWidth: 1.2,
          },
        ],
      },
      options: {
        ...chartOptions,
        scales: {
          ...chartOptions.scales,
          y: { ...chartOptions.scales.y, suggestedMin: 4, suggestedMax: 15 },
        },
      },
    });
  }
}

el("btn-export-patient-pdf").addEventListener("click", () => {
  if (!selectedPatientDetail || !window.jspdf) return;
  const { patient, medications, assessment } = selectedPatientDetail;
  const { filteredRecords, filteredAdherence } = getFilteredDetailData();
  const rangeLabel = getDetailRangeLabel(detailRangeFilter);
  const { hasHtn, hasDm, label } = getConditionFlags(patient);
  const emergencyContacts = getPatientEmergencyContacts(patient);
  const contactsStr =
    emergencyContacts.length > 0
      ? emergencyContacts
          .map(
            (c) =>
              `${c.name}${c.relationship ? ` (${c.relationship})` : ""}: ${c.phone}`,
          )
          .join("; ")
      : "None";

  const { jsPDF } = window.jspdf;
  const docPdf = new jsPDF();

  docPdf.setFontSize(14);
  docPdf.text("SugarBeat Clinician Portal - Patient Summary", 14, 16);
  docPdf.setFontSize(9);
  docPdf.text(
    `Clinician: ${currentDoctor.fullName} | Clinic: ${currentDoctor.clinicName}`,
    14,
    22,
  );
  docPdf.text(
    `Generated: ${new Date().toLocaleString("en-MY")} | Range: ${rangeLabel}`,
    14,
    27,
  );
  docPdf.setDrawColor(215, 218, 230);
  docPdf.line(14, 30, 196, 30);

  docPdf.setFontSize(10);
  docPdf.text(
    `Patient: ${patient.userName} | Age: ${computeAgeFromPatient(patient)}y | Gender: ${patient.userGender || "-"} | BMI: ${computeBmiFromPatient(patient)}`,
    14,
    37,
  );
  docPdf.text(`Condition: ${label} | Risk: ${assessment.combinedRisk}`, 14, 43);

  const taken = filteredAdherence.filter((l) => l.status === "Taken").length;
  const totalLogs = filteredAdherence.length;
  const adhRate = totalLogs > 0 ? Math.round((taken / totalLogs) * 100) : 100;
  docPdf.text(
    `Active Medications: ${medications.length} | Adherence (${rangeLabel}): ${adhRate}% (${taken}/${totalLogs} doses)`,
    14,
    49,
  );

  const wrappedContacts = docPdf.splitTextToSize(
    `Emergency Contacts: ${contactsStr}`,
    182,
  );
  docPdf.text(wrappedContacts, 14, 55);
  const tableStartY = 55 + wrappedContacts.length * 4.5 + 3;

  const rows = [...filteredRecords].reverse().map((r) => {
    const a = evaluateClinicalRisk(r, hasHtn, hasDm);
    return [
      formatDateTime(r.recordTime),
      r.period || "-",
      hasHtn && r.systolic != null
        ? `${String(r.systolic)}/${String(r.diastolic)}`
        : "-",
      hasDm && r.glucoseValue != null ? String(r.glucoseValue) : "-",
      hasDm && r.glucoseType ? r.glucoseType : "-",
      a.combinedRisk,
    ];
  });

  docPdf.autoTable({
    head: [
      ["Timestamp", "Period", "BP (mmHg)", "Glucose (mmol/L)", "Type", "Risk"],
    ],
    body: rows,
    startY: tableStartY,
    styles: { fontSize: 8, cellPadding: 2.5 },
    headStyles: { fillColor: [23, 16, 92], textColor: 255 },
  });

  const safeName = String(patient.userName || "Patient").replace(
    /[^a-zA-Z0-9]/g,
    "_",
  );
  docPdf.save(`SugarBeat_Clinical_${safeName}_${detailRangeFilter}.pdf`);
  writeAuditLog(
    "EXPORT_PATIENT_PDF",
    patient.uid,
    `${safeName} (${rangeLabel})`,
  );
  showToast(`Patient PDF summary exported (${rangeLabel}).`, "success");
});

// =========================================================================
// 13. HIGH-RISK ALERT INBOX & WIDESCREEN QUICK-TRIAGE RAIL
// =========================================================================
function startAlertsInboxListener() {
  const q = query(
    collection(db, "doctor_alerts"),
    where("doctorId", "==", currentDoctor.id),
  );

  alertsSub = onSnapshot(
    q,
    (snapshot) => {
      const list = snapshot.docs.map((d) => ({ id: d.id, ...d.data() }));
      list.sort((a, b) => {
        const da = parseDate(a.createdAt)?.getTime() || 0;
        const dbTime = parseDate(b.createdAt)?.getTime() || 0;
        return dbTime - da;
      });

      if (!isInitialAlertsLoad) {
        snapshot.docChanges().forEach((change) => {
          if (change.type === "added") {
            const data = change.doc.data();
            const st = data.status === "Sent" ? "New" : data.status;
            if (
              !knownAlertIds.has(change.doc.id) &&
              (st === "New" || st === "Sent")
            ) {
              const vitals = [];
              if (data.systolic)
                vitals.push(`BP ${data.systolic}/${data.diastolic} mmHg`);
              if (data.glucoseValue != null)
                vitals.push(`Glucose ${data.glucoseValue} mmol/L`);
              showToast(
                `High-Risk Alert: ${data.patientName} (${vitals.join(", ")})`,
                "alert",
              );
            }
          }
        });
      }

      list.forEach((a) => knownAlertIds.add(a.id));
      isInitialAlertsLoad = false;
      allAlerts = list;
      renderAlertsInbox();
      renderQuickAlertsRail();
    },
    () => {
      showToast("Could not stream high-risk alerts.", "alert");
    },
  );
}

el("alert-status-filter").addEventListener("change", renderAlertsInbox);

function renderQuickAlertsRail() {
  const rail = el("quick-alerts-rail");
  if (!rail) return;

  const recent = allAlerts.slice(0, 6);
  if (recent.length === 0) {
    rail.innerHTML = `<p class="text-xs text-[var(--text-muted)] text-center py-8">No alerts transmitted yet.</p>`;
    return;
  }

  rail.innerHTML = recent
    .map((a) => {
      const st = a.status === "Sent" ? "New" : a.status;
      const badgeClass =
        st === "Resolved"
          ? "badge-resolved"
          : st === "Reviewed"
            ? "badge-reviewed"
            : st === "Seen"
              ? "badge-seen"
              : "badge-new";
      const vitals = [];
      if (a.systolic != null)
        vitals.push(`${escapeHtml(a.systolic)}/${escapeHtml(a.diastolic)} mmHg`);
      if (a.glucoseValue != null)
        vitals.push(`${escapeHtml(a.glucoseValue)} mmol/L`);

      return `
        <button type="button" data-rail-patient="${escapeHtml(a.patientId)}" class="w-full text-left p-3 rounded-xl bg-[var(--surface-subtle)] hover:bg-[var(--surface-hover)] border border-[var(--border-subtle)] transition">
          <div class="flex items-center justify-between gap-2 mb-1">
            <span class="text-xs font-bold truncate">${escapeHtml(a.patientName || "Patient")}</span>
            <span class="badge-clinical ${badgeClass} text-[9px]">${escapeHtml(st)}</span>
          </div>
          <p class="font-mono text-[11px] font-bold" style="color: var(--status-danger-text);">${vitals.length > 0 ? vitals.join(" • ") : "High-Risk Alert"}</p>
          <p class="text-[10.5px] text-[var(--text-muted)] mt-0.5">${escapeHtml(formatDateTime(a.createdAt))}</p>
        </button>`;
    })
    .join("");

  rail.querySelectorAll("[data-rail-patient]").forEach((btn) => {
    btn.addEventListener("click", () =>
      openPatientDetail(btn.dataset.railPatient),
    );
  });
}

function renderAlertsInbox() {
  const openCount = allAlerts.filter(
    (a) => a.status === "Sent" || a.status === "New" || a.status === "Seen",
  ).length;
  const unreadNewCount = allAlerts.filter(
    (a) => a.status === "Sent" || a.status === "New",
  ).length;

  el("stat-open-alerts").textContent = String(openCount);
  if (unreadNewCount > 0) {
    navAlertBadge.textContent = String(unreadNewCount);
    navAlertBadge.classList.remove("hidden");
  } else {
    navAlertBadge.classList.add("hidden");
  }

  const filter = el("alert-status-filter").value;
  const filtered = allAlerts.filter((a) => {
    const portalStatus = a.status === "Sent" ? "New" : a.status;
    if (filter === "ALL") return true;
    return portalStatus === filter;
  });

  const container = el("alerts-inbox-list");
  if (filtered.length === 0) {
    container.innerHTML = `<div class="clinical-card p-8 text-center text-[var(--text-muted)] text-xs col-span-full">No alerts in selected category.</div>`;
    return;
  }

  container.innerHTML = filtered
    .map((a) => {
      const portalStatus = a.status === "Sent" ? "New" : a.status;
      const badgeClass =
        portalStatus === "Resolved"
          ? "badge-resolved"
          : portalStatus === "Reviewed"
            ? "badge-reviewed"
            : portalStatus === "Seen"
              ? "badge-seen"
              : "badge-new";

      const vitals = [];
      if (a.systolic != null)
        vitals.push(`BP: ${escapeHtml(a.systolic)}/${escapeHtml(a.diastolic)} mmHg`);
      if (a.glucoseValue != null) {
        vitals.push(
          `Glucose: ${escapeHtml(a.glucoseValue)} mmol/L (${escapeHtml(a.glucoseType || "Before meal")})`,
        );
      }

      return `
        <div class="clinical-card p-4 space-y-3">
          <div class="flex flex-wrap items-start justify-between gap-2">
            <div>
              <div class="flex flex-wrap items-center gap-2">
                <span class="font-bold text-sm">${escapeHtml(a.patientName || "Patient")}</span>
                <span class="badge-clinical ${badgeClass}">${escapeHtml(portalStatus)}</span>
                <span class="badge-clinical badge-pink font-mono">${escapeHtml(a.riskLevel || "HIGH")}</span>
              </div>
              <p class="text-[11px] text-[var(--text-muted)] font-mono mt-0.5">
                ${escapeHtml(a.patientCondition || "")} &bull; ${escapeHtml(formatDateTime(a.createdAt))}
              </p>
            </div>
            <button type="button" data-jump-patient="${escapeHtml(a.patientId)}" class="btn-clinical-secondary text-xs">
              View Chart &rarr;
            </button>
          </div>

          <div class="alert-panel-red text-xs space-y-1">
            <p class="font-mono font-bold">${vitals.length > 0 ? vitals.join("  •  ") : "High-Risk Elevation"}</p>
            ${a.symptomNote ? `<p class="text-[11.5px]">Patient note: "${escapeHtml(a.symptomNote)}"</p>` : ""}
          </div>

          <div class="space-y-2">
            <label class="block text-[10.5px] font-bold uppercase tracking-wider text-[var(--text-muted)]">
              Clinical Review Notes
            </label>
            <textarea id="notes-${escapeHtml(a.id)}" rows="2" placeholder="Document clinical guidance or follow-up orders..." class="clinical-textarea text-xs">${escapeHtml(a.doctorNotes || "")}</textarea>
            <div class="flex items-center justify-end gap-2">
              <select id="status-${escapeHtml(a.id)}" class="clinical-select w-auto font-semibold text-xs">
                <option value="New" ${portalStatus === "New" ? "selected" : ""}>New</option>
                <option value="Seen" ${portalStatus === "Seen" ? "selected" : ""}>Seen</option>
                <option value="Reviewed" ${portalStatus === "Reviewed" ? "selected" : ""}>Reviewed</option>
                <option value="Resolved" ${portalStatus === "Resolved" ? "selected" : ""}>Resolved</option>
              </select>
              <button type="button" data-save-alert="${escapeHtml(a.id)}" class="btn-clinical-primary text-xs">
                Save Review
              </button>
            </div>
          </div>
        </div>`;
    })
    .join("");

  container.querySelectorAll("[data-jump-patient]").forEach((btn) => {
    btn.addEventListener("click", () =>
      openPatientDetail(btn.dataset.jumpPatient),
    );
  });

  container.querySelectorAll("[data-save-alert]").forEach((btn) => {
    btn.addEventListener("click", async () => {
      const alertId = btn.dataset.saveAlert;
      const newStatus = el(`status-${alertId}`).value;
      const notes = el(`notes-${alertId}`).value.trim();

      btn.disabled = true;
      btn.textContent = "Saving...";
      try {
        await updateDoc(doc(db, "doctor_alerts", alertId), {
          status: newStatus === "New" ? "Sent" : newStatus,
          doctorNotes: notes,
          updatedAt: new Date().toISOString(),
        });
        await writeAuditLog("UPDATE_ALERT_STATUS", alertId, newStatus);
        showToast(`Alert updated to "${newStatus}".`, "success");
      } catch (_) {
        showToast("Update rejected. Check permissions.", "alert");
      } finally {
        btn.disabled = false;
        btn.textContent = "Save Review";
      }
    });
  });
}

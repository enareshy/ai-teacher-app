# Data inventory

What personal data AI Teacher handles, where it is kept and why. Use it for India's
Digital Personal Data Protection Act (DPDP) and Play's Data safety form. Check it again
whenever a feature changes.

**Rules the app follows for children (under 18):** no ads, no tracking or analytics, no
profiling for marketing, and progress is backed up to the server only after a parent
agrees. Nothing is sold or shared for advertising.

| Data | Where it is kept | Why | Who sees it | How it is removed |
|---|---|---|---|---|
| Mobile number | Firebase Authentication (Google), once real sign-in is on | Sign-in | You (the app owner) in the Firebase console | Settings > Delete my account deletes the sign-in account |
| Name, school, class, board, avatar, language | On the phone only | Shown in the app, picks the books | Nobody else | Delete my account, or uninstall |
| Age answer (under or over 18) | On the phone | Decides whether a parent must agree | Nobody else | Delete my account |
| Parent's mobile number | Server consent record, scrambled with a secret (not stored as typed) | Proves a parent agreed (DPDP Section 9) | You | Parent withdraws consent, or Delete my account |
| Progress, practice answers, revision schedule, study time per chapter, videos watched, stars, classes, boss battle results, summary by subject | On the phone; backed up to the server under a random id (no name or number) only for adults or after parental consent | Lets progress come back on a new phone; the parent who agreed sees the summary by subject on the parent page | You, and the parent who gave consent (after a code to their number) | Delete my account or withdrawing consent removes the server copy |
| Questions to the teacher, photos of questions | Sent to the server, which sends them to Anthropic (Claude) to answer; not saved on the server | Answer the question | Anthropic processes them under its API terms (not used for training) | Not kept by the app's server |
| Questions with the student's own AI key | Sent from the phone straight to the company the student linked (Anthropic, OpenAI, Google or xAI) | Answer the question with the student's own account | That company, under the student's own terms with it | The student's own account at that company |
| Student's own AI keys | Phone's secure storage only (Android Keystore) | Call the linked company | Nobody else; never sent to the app's server | Unlink in Settings, or Delete my account |
| Reported answers | Server, `reports.jsonl`: chapter, question, answer, reason | Fix wrong answers | You | Delete the file entries on request |
| Voice | Turned into text on the phone while the mic button is on; no recording kept | Voice questions | Nobody | Nothing kept |
| Videos | Played from YouTube in privacy-enhanced mode | Lessons | YouTube sees that a video was played (like any embedded video) | Not kept by the app |
| Connector (/mcp) | Serves book content only; no personal data | Students' own chat apps | Anyone with the address (content is public study material) | Nothing personal kept |

**Download my data:** Settings > Download my data shows everything kept on the phone and
on the server for this student.

**Before launch:** name a grievance contact (`PRIVACY_CONTACT`), publish `/privacy` and
`/delete-account` addresses in Play, and have a lawyer review this table and the
privacy page.

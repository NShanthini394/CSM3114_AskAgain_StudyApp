"""Create a report-ready overview of the released AskAgain app."""
from pathlib import Path
from reportlab.lib import colors
from reportlab.lib.enums import TA_CENTER, TA_LEFT
from reportlab.lib.pagesizes import A4
from reportlab.lib.styles import getSampleStyleSheet, ParagraphStyle
from reportlab.lib.units import mm
from reportlab.platypus import (SimpleDocTemplate, Paragraph, Spacer, Table, TableStyle,
                                PageBreak, KeepTogether, HRFlowable)
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "output" / "pdf" / "AskAgain_Final_App_Overview.pdf"
OUT.parent.mkdir(parents=True, exist_ok=True)
FONT = ROOT / "assets" / "fonts" / "Inter"
pdfmetrics.registerFont(TTFont("Inter", str(FONT / "Regular.ttf")))
pdfmetrics.registerFont(TTFont("Inter-Bold", str(FONT / "Bold.ttf")))
INK = colors.HexColor("#17263F")
MUTED = colors.HexColor("#5D6B82")
BLUE = colors.HexColor("#4F46E5")
PALE = colors.HexColor("#F2F4FF")
TEAL = colors.HexColor("#007A5E")
LINE = colors.HexColor("#D9DFEA")

styles = getSampleStyleSheet()
styles.add(ParagraphStyle(name="CoverTitle", fontName="Inter-Bold", fontSize=30, leading=36,
                          textColor=INK, alignment=TA_LEFT, spaceAfter=8))
styles.add(ParagraphStyle(name="Deck", fontName="Inter", fontSize=13, leading=20,
                          textColor=MUTED, spaceAfter=14))
styles.add(ParagraphStyle(name="H1x", fontName="Inter-Bold", fontSize=19, leading=24,
                          textColor=INK, spaceBefore=1, spaceAfter=9))
styles.add(ParagraphStyle(name="H2x", fontName="Inter-Bold", fontSize=11, leading=14,
                          textColor=BLUE, spaceBefore=7, spaceAfter=4))
styles.add(ParagraphStyle(name="Bodyx", fontName="Inter", fontSize=9.1, leading=13.3,
                          textColor=INK, spaceAfter=5))
styles.add(ParagraphStyle(name="Smallx", fontName="Inter", fontSize=7.6, leading=10.5,
                          textColor=MUTED, spaceAfter=3))
styles.add(ParagraphStyle(name="Cellx", fontName="Inter", fontSize=7.7, leading=10.4,
                          textColor=INK))
styles.add(ParagraphStyle(name="CellHeadx", fontName="Inter-Bold", fontSize=7.7, leading=10,
                          textColor=colors.white))
styles.add(ParagraphStyle(name="Calloutx", fontName="Inter-Bold", fontSize=10, leading=14,
                          textColor=TEAL))

def P(text, style="Bodyx"):
    return Paragraph(text, styles[style])

def table(rows, widths, header=True, font=7.7):
    cooked = [[P(str(c), "CellHeadx" if header and r == 0 else "Cellx") for c in row]
              for r, row in enumerate(rows)]
    t = Table(cooked, colWidths=widths, repeatRows=1 if header else 0, hAlign="LEFT")
    commands = [("VALIGN", (0,0), (-1,-1), "TOP"), ("LEFTPADDING", (0,0),(-1,-1),6),
                ("RIGHTPADDING", (0,0),(-1,-1),6), ("TOPPADDING", (0,0),(-1,-1),5),
                ("BOTTOMPADDING", (0,0),(-1,-1),5), ("GRID",(0,0),(-1,-1),.35,LINE)]
    if header: commands += [("BACKGROUND",(0,0),(-1,0),INK)]
    for r in range(1 if header else 0, len(rows)):
        if r % 2: commands.append(("BACKGROUND",(0,r),(-1,r),colors.HexColor("#F7F8FB")))
    t.setStyle(TableStyle(commands))
    return t

def footer(canvas, doc):
    canvas.saveState(); w,h=A4
    canvas.setStrokeColor(LINE); canvas.line(18*mm, 14*mm, w-18*mm, 14*mm)
    canvas.setFont("Inter", 7.5); canvas.setFillColor(MUTED)
    canvas.drawString(18*mm, 9.5*mm, "ASKAGAIN  |  FINAL APP OVERVIEW  |  CSM3114")
    canvas.drawRightString(w-18*mm, 9.5*mm, f"{doc.page}")
    canvas.restoreState()

doc = SimpleDocTemplate(str(OUT), pagesize=A4, rightMargin=18*mm, leftMargin=18*mm,
                        topMargin=17*mm, bottomMargin=20*mm, title="AskAgain Final App Overview",
                        author="AskAgain Project")
story=[]
# Cover / executive overview
story += [Spacer(1,22*mm), P("ASKAGAIN", "H2x"), P("Final App Overview", "CoverTitle"),
          P("A report companion covering the released Android revision app: its interface, learning workflows, features, and implementation.", "Deck"),
          HRFlowable(width="100%", thickness=2, color=BLUE, spaceBefore=3, spaceAfter=14),
          P("Project identity", "H2x"),
          P("AskAgain is a Flutter-based revision notebook for university learners. It supports self-paced study aligned with UN Sustainable Development Goal 4 (Quality Education). Learners organise questions by subject and chapter, practise recall, and return to items on a schedule.", "Bodyx"),
          table([["Build", "Platform", "Primary audience", "Core learning loop"],
                 ["Version 1.7.7 (build 17)", "Android", "University learners", "Create / review / practise / revisit"]],
                [34*mm, 31*mm, 43*mm, 56*mm]), Spacer(1,10),
          P("What makes the app distinctive", "H2x"),
          P("The app connects optional AI-assisted note drafting with evidence references, student review, active recall, spaced revision, and focused practice for weak areas. AI-generated questions remain editable drafts until the learner approves them.", "Bodyx"),
          P("Scope of this document", "H2x"),
          P("This is app documentation to support the CSM3114 final report. It is not the complete assessed technical and business report, and it does not substitute for project diagrams, measured test results, competitor research, or APA references. Features described as implemented were cross-checked against the current project source and README.", "Smallx"),
          Spacer(1,12), P("APP AT A GLANCE", "H2x"),
          table([["25", "4", "3", "5"], ["Documented screen widgets", "Bottom navigation destinations", "Question creation routes", "Bundled font families"]],
                [40*mm,40*mm,40*mm,44*mm]), PageBreak()]

# UI / navigation
story += [P("01  |  Interface and navigation", "H1x"),
          P("The app uses four persistent bottom-navigation destinations. Detail and form screens open as routes through Flutter Navigator. Home also links to exam goals, profile/settings, revision actions, and learning content.", "Bodyx"),
          table([["Destination", "Main interface purpose", "Typical next action"],
                 ["Home", "Due revision, subject access, upcoming exams, and shortcuts to create or study.", "Start due revision; open a subject; add an exam goal."],
                 ["Subjects", "Colour-coded subject folders, chapters, and question access.", "Open a chapter; add or move learning material."],
                 ["Revision", "Entry point for due and scoped revision sessions.", "Choose a practice format and start a session."],
                 ["Progress", "Study totals, mastery by subject/chapter, and recent sessions.", "Inspect history or focus on weaker material."]],
                [30*mm,79*mm,55*mm]),
          P("Key UI screens", "H2x"),
          table([["Screen", "What the learner sees and does"],
                 ["Sign in / Register", "Guest entry, Google sign-in, email sign-in, or account creation."],
                 ["Profile setup / Tutorial", "Set display name and education level; learn the core workflow or skip the walkthrough."],
                 ["Subject / Chapter", "Browse a subject's chapters and study content; create, edit, or organise questions and notes."],
                 ["Create from Notes", "Choose a PDF or pasted text, scope the source, set question count/difficulty, and request AI drafts."],
                 ["Review Question Set", "Inspect source-linked drafts, edit or add questions, approve them, and finalise the set."],
                 ["Read & Learn / Revision", "Reveal answers, respond in a selected format, compare with expected answers, and rate recall."],
                 ["Progress / History", "Review study totals, mastery summaries, recent sessions, and session details."],
                 ["Profile and Settings", "Adjust appearance, text size, reminders, account controls, and app information."]],
                [43*mm,121*mm]),
          P("Visual assets note: the proposal wireframe PDF contains early design sketches, not screenshots of the released v1.7.7 interface. They should be replaced with current-device captures in the final report's implementation section.", "Smallx"),
          PageBreak()]

# Full inventory
story += [P("02  |  Screen inventory", "H1x"),
          P("The source guide identifies 25 screen widgets, above the brief's minimum of 10. The inventory spans entry, study preparation, practice, tracking, and settings.", "Bodyx"),
          table([["Area", "Screens / routes", "Role"],
                 ["Entry and onboarding", "Splash; Sign In / Register; Profile Setup; Tutorial", "Start a guest or account session and explain first use."],
                 ["Study organisation", "Home; Subjects; Subject Detail; Chapter Detail; Question Bank; Note Reviews", "Keep study material organised and discoverable."],
                 ["Question creation", "Add Question Choice; Question Editor; Create from Notes; Review Question Set", "Create manually or draft from notes, then review before use."],
                 ["Learning and practice", "Read & Learn; Practice; Revision; Needs Attention", "Support flashcards, written work, blanks, matching, due review, and focused revision."],
                 ["Progress and planning", "Progress; Revision History; Session Details; Exam Goals; Exam Editor", "Track activity and mastery, inspect attempts, and plan around exams."],
                 ["Account and information", "Profile and Settings; About AskAgain", "Personalise display and reminders; manage account and licences."]],
                [35*mm,69*mm,60*mm]),
          Spacer(1,9), P("Main learner journey", "H2x"),
          table([["1  Prepare", "2  Create", "3  Practise", "4  Revisit"],
                 ["Enter as guest or sign in. Add subjects and chapters.", "Write Q&A manually, paste notes, or select readable PDF text for AI drafting.", "Review cards, then use flashcards, written responses, blanks, or matching.", "Rate recall; return to due items and use progress / Needs Attention to guide study."]],
                [41*mm,41*mm,41*mm,41*mm]),
          Spacer(1,9), P("Screen navigation and feature details should be paired with current app screenshots in the submitted technical report. The table above is a screen map, not a substitute for visual evidence.", "Smallx"), PageBreak()]

# Features
story += [P("03  |  Features and functions", "H1x"),
          table([["Feature group", "Implemented behavior"],
                 ["Accounts and persistence", "Guest mode; Google and email/password authentication; guest-record import; per-user Firestore records; account sign-out and deletion flows."],
                 ["Study organisation", "Colour-coded subjects, chapters, question search/filter/edit/move, and saved note collections."],
                 ["Manual authoring", "Create and edit question-answer material without AI; subject/chapter assignment supports organisation."],
                 ["AI-assisted notes", "Select a readable PDF or paste notes; choose content scope, question count, difficulty, and output language; view job progress; review/edit source-linked drafts before finalising."],
                 ["Read & Learn", "One-card-at-a-time study, answer reveal, source inspection where available, and three recall ratings."],
                 ["Practice modes", "Written answers with self-assessment; optional confirmed AI feedback; locally derived fill-in-the-blanks and matching rounds."],
                 ["Spaced revision", "Recall ratings update review timing; due queues can be launched from Home, Revision, and reminders."],
                 ["Needs Attention", "Use recent difficulty/recall signals to collect weak or confusing items for focused study."],
                 ["Progress and exams", "Question and due totals, distinct study days, mastery summaries, recent sessions/history, and dated exam goals."],
                 ["Personalisation", "Device/light/dark theme, five bundled font families, four app text-size choices, and daily reminder settings with quiet-hour handling."]],
                [36*mm,128*mm]),
          Spacer(1,5), P("AI source workflow", "H2x"),
          P("For PDF input, selectable text is extracted on-device with page numbering. The selected text is sent to Gemini only after user confirmation. Returned items carry a page reference and quote; local checks compare quotes against the source. This is a traceability aid, not a proof that every generated answer is correct. The learner remains responsible for reviewing and editing the set.", "Bodyx"),
          PageBreak()]

# Tech / data
story += [P("04  |  Implementation overview", "H1x"),
          table([["Layer", "Current implementation"],
                 ["Mobile framework", "Flutter / Dart Android application; package identifier com.shanthini.askagain."],
                 ["UI and navigation", "Flutter screen widgets; Navigator routes; four-item NavigationBar."],
                 ["State", "Provider with a shared Notebook ChangeNotifier; separate generation job state for progress, errors, retry, and cancellation."],
                 ["Local persistence", "SharedPreferences supports guest records and selected local preferences."],
                 ["Cloud services", "Firebase Authentication and Cloud Firestore; per-user record hierarchy under users/{uid}/records/{recordId}."],
                 ["AI integration", "Firebase AI Logic calls Gemini for note-to-question generation and optional written-answer feedback."],
                 ["Android integration", "Android PDFBox text extraction is bridged to Flutter through a method channel; reminders use local notifications."],
                 ["Validation and lists", "Forms and source constraints validate important inputs; questions, exams, history, and other data-driven content use dynamic lists; subject folders use a responsive layout."]],
                [37*mm,127*mm]),
          P("Representative data records", "H2x"),
          P("The project stores typed records such as profile, subject, chapter, question, document, exam, and attempt within the signed-in user's records collection. Guest data is local. Firestore security rules scope access to the authenticated UID. The record path is a high-level map; consult the code for field-level schemas.", "Bodyx"),
          P("State flow", "H2x"),
          table([["Notebook", "UI screens", "Firebase / local store"],
                 ["Provider ChangeNotifier holds app/session records and notifies consumers.", "Screens read and update shared state; Navigator opens focused detail routes.", "Records persist locally in guest mode or under the authenticated user's Firestore path."]],
                [54*mm,54*mm,56*mm]),
          Spacer(1,8), P("Accessibility and privacy", "H2x"),
          P("Appearance settings include font, theme, and text size, and layouts are designed to adapt to larger text. Source notes and written answers are sent to the AI service only following confirmation. The app includes guest data deletion and registered account deletion flows. Review current privacy and AI-service disclosures before public distribution.", "Bodyx"),
          PageBreak()]

# limits / report checklist / sources
story += [P("05  |  Limits, evidence, and report use", "H1x"),
          P("Current scope and practical limits", "H2x"),
          table([["Area", "Limit to state accurately"],
                 ["PDF reading", "Text extraction does not perform OCR; scanned/image-only pages, handwriting, and image-only equations need transcription."],
                 ["AI reliability", "Generation depends on network, Firebase/App Check configuration, model availability, and shared service quota. Output may be fewer items than requested."],
                 ["Answer quality", "Page-quote matching supports traceability but does not validate complete reasoning or correctness. Review before studying."],
                 ["Study outcomes", "The app is designed to support revision; no measured improvement in retention or causal SDG impact is established by the codebase."],
                 ["Scale and release", "Client-side request limits suit a project demo; public release needs a separate review of trusted limits, privacy disclosures, security, and platform distribution."]],
                [32*mm,132*mm]),
          P("Items to complete in the assessed final report", "H2x"),
          P("Add the required executive summary and contents; problem/objectives and SDG rationale; Flutter and technology analysis; use-case diagram, widget tree, navigation flow, and Firestore model; current interface screenshots with explanation; test cases with expected and observed results; conclusion and future work; and the business section with evidence-based opportunities, competitor/market analysis, value proposition, model, prioritisation, and sustainability plan. The brief specifies APA citations (minimum three references), Times New Roman 12 pt with 1.5 spacing, and one combined PDF for Parts A and B.", "Bodyx"),
          P("Source basis", "H2x"),
          P("This overview was prepared from the supplied CSM3114 vetted assessment brief, the current AskAgain Flutter project source (version 1.7.7+17), the project README, and the internal code guide. The older proposal wireframes and earlier app summary were consulted only as historical context; they are not represented here as final screenshots or current version evidence.", "Smallx"),
          P("Suggested APA references to add to the final report", "H2x"),
          P("United Nations. (n.d.). <i>Goal 4: Ensure inclusive and equitable quality education and promote lifelong learning opportunities for all.</i> https://sdgs.un.org/goals/goal4<br/>Flutter. (n.d.). <i>Flutter documentation.</i> https://docs.flutter.dev/<br/>Firebase. (n.d.). <i>Firebase documentation.</i> https://firebase.google.com/docs<br/><br/>These are starting points only. Add and cite suitable academic sources for active recall/spaced learning, framework comparison, and any market or competitor claims; verify publication details and APA formatting before submission.", "Smallx"),
          Spacer(1,5), P("Prepared as a technical app overview to support the CSM3114 final project report.", "Calloutx")]

doc.build(story, onFirstPage=footer, onLaterPages=footer)
print(OUT)

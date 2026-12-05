// Privacy Policy and Terms of Service text, converted from the web app's
// pages/legal/PrivacyPolicyPage.tsx, TermsOfServicePage.tsx and legalConfig.ts
// (generated: edit the web files and regenerate, or edit here directly).
//
// Before publishing: have both documents reviewed by your legal counsel, and
// keep the company details below the same as the web's legalConfig.ts.

/// Company details used in the documents (web legalConfig.ts).
class Legal {
  Legal._();

  static const product = 'BTrillions HRM';
  static const brand = 'BTrillions';
  static const legalEntity = 'POSSIVIO CLOUD COMPUTING SERVICES L.L.C';
  static const address = 'Office 621, Blue Bay Tower, AL ABRAJ STREET, MARASI DRIVE, BUSINESS BAY, Dubai';
  static const privacyEmail = 'info@possivio.ae';
  static const contactEmail = 'info@possivio.ae';
  static const website = 'https://btrillions.ae';
  static const governingLaw = 'the laws of the United Arab Emirates as applied in the Emirate of Dubai';
  static const courts = 'the courts of Dubai, United Arab Emirates';
  static const hostingRegion = 'Hostinger, Lithuania';
  static const privacyUpdated = '28 October 2026';
  static const termsUpdated = '28 October 2026';
}

/// A run of text: plain, bold, an email address, or a link to another page.
class LegalSpan {
  const LegalSpan(this.text, {this.bold = false, this.email, this.route});

  final String text;
  final bool bold;
  final String? email;
  final String? route;
}

enum LegalBlockKind { paragraph, heading, list }

class LegalBlock {
  const LegalBlock.paragraph(this.spans)
      : kind = LegalBlockKind.paragraph,
        items = const [];
  const LegalBlock.heading(this.spans)
      : kind = LegalBlockKind.heading,
        items = const [];
  const LegalBlock.list(this.items)
      : kind = LegalBlockKind.list,
        spans = const [];

  final LegalBlockKind kind;
  final List<LegalSpan> spans;
  final List<List<LegalSpan>> items;
}

class LegalSection {
  const LegalSection(this.id, this.title, this.blocks);

  final String id;
  final String title;
  final List<LegalBlock> blocks;
}

class LegalDoc {
  const LegalDoc({
    required this.title,
    required this.updated,
    required this.intro,
    required this.sections,
    required this.otherRoute,
    required this.otherLabel,
  });

  final String title;
  final String updated;
  final List<LegalBlock> intro;
  final List<LegalSection> sections;

  /// The other document (Privacy <-> Terms).
  final String otherRoute;
  final String otherLabel;
}

const privacyPolicy = LegalDoc(
  title: 'Privacy Policy',
  updated: Legal.privacyUpdated,
  otherRoute: '/terms',
  otherLabel: 'Terms of Service',
  intro: [
    LegalBlock.paragraph([LegalSpan('Your privacy matters to us. This policy describes how ${Legal.product} handles personal information, including attendance and biometric data, on behalf of the organisations that use it.')]),
  ],
  sections: [
    LegalSection('who-we-are', 'Who we are and what this policy covers', [
      LegalBlock.paragraph([LegalSpan('${Legal.product} (the “Service”) is a workforce attendance and HR platform provided by ${Legal.legalEntity} (“${Legal.brand}”, “we”, “us”), ${Legal.address}.')]),
      LegalBlock.paragraph([LegalSpan('This policy explains what personal information the Service processes, why, how it is protected and the choices available to you. It applies to the web application, the employee portal, the mobile app and the connections between the Service and biometric attendance devices.')]),
    ]),
    LegalSection('roles', 'Our role and your employer\'s role', [
      LegalBlock.paragraph([LegalSpan('The Service is used by organisations (“Customers”), usually employers, to manage their own workforce.')]),
      LegalBlock.list([
        [LegalSpan('For employee and attendance data', bold: true), LegalSpan(', the Customer decides what is collected and why. The Customer is the data controller and we act as a data processor (service provider), processing that data only on the Customer\'s instructions and to provide the Service.')],
        [LegalSpan('For the account and contact details of Customer administrators', bold: true), LegalSpan(', and for information needed to run, secure and support the Service, we act as controller.')],
      ]),
      LegalBlock.paragraph([LegalSpan('If you are an employee of a Customer, your employer is your first point of contact for questions about your data, including access or correction requests. We will assist your employer in responding.')]),
    ]),
    LegalSection('information', 'Information we process', [
      LegalBlock.heading([LegalSpan('Account information')]),
      LegalBlock.list([
        [LegalSpan('Username, email address, role and permissions, branch assignments and account status.')],
        [LegalSpan('Passwords are never stored in readable form; they are stored as secure one-way hashes.')],
      ]),
      LegalBlock.heading([LegalSpan('Employee profile information (provided by the Customer)')]),
      LegalBlock.list([
        [LegalSpan('Name, employee code, email, phone, designation, department, branch, team and joining date.')],
        [LegalSpan('Where the Customer chooses to record them: date of birth, gender, national ID number and photo.')],
      ]),
      LegalBlock.heading([LegalSpan('Attendance and time information')]),
      LegalBlock.list([
        [LegalSpan('Punch times and directions (in/out), the device used, and manual corrections with who made them.')],
        [LegalSpan('Calculated attendance: worked hours, lateness, early departures, overtime, shifts and schedules.')],
        [LegalSpan('Leave requests and approvals, attendance correction requests, overtime approvals and violations.')],
      ]),
      LegalBlock.heading([LegalSpan('Location and mobile app information (only when the Customer enables mobile punch)')]),
      LegalBlock.list([
        [LegalSpan('The location (GPS coordinates and accuracy) at the moment an employee clocks in or out from the mobile app, and the work location it matched.')],
        [LegalSpan('Information about the phone used to punch (an app installation identifier, phone model, operating system and app version), used to detect punches from another person\'s phone.')],
        [LegalSpan('Where the Customer turns on live location for an employee: the location every few minutes '), LegalSpan('only while the employee is clocked in', bold: true), LegalSpan(' (see section 5).')],
      ]),
      LegalBlock.heading([LegalSpan('Biometric information')]),
      LegalBlock.list([
        [LegalSpan('Fingerprint and face templates captured by the Customer\'s attendance devices (see section 4).')],
      ]),
      LegalBlock.heading([LegalSpan('Device and technical information')]),
      LegalBlock.list([
        [LegalSpan('Device serial numbers, models, firmware details, network addresses and connection status.')],
        [LegalSpan('Security and audit records, such as sign-ins and administrative actions performed in the Service.')],
      ]),
      LegalBlock.heading([LegalSpan('Communications')]),
      LegalBlock.list([
        [LegalSpan('In-app notifications and announcements sent within the Service, and messages you send to our support.')],
      ]),
    ]),
    LegalSection('biometrics', 'Biometric data', [
      LegalBlock.paragraph([LegalSpan('Biometric data is sensitive and we treat it with additional care.')]),
      LegalBlock.list([
        [LegalSpan('Fingerprints and faces are enrolled on the Customer\'s attendance devices. Devices convert them into templates (mathematical representations); the Service stores templates, not fingerprint or face images.')],
        [LegalSpan('Templates are used '), LegalSpan('only', bold: true), LegalSpan(' to identify employees at the Customer\'s own devices and to copy enrolments between the Customer\'s devices. They are never used for any other purpose, sold or shared with third parties.')],
        [LegalSpan('Templates are deleted when the employee\'s record is deleted, or earlier on the Customer\'s instruction.')],
        [LegalSpan('The Customer is responsible for informing employees and obtaining any consent required by law before enrolling biometric data, and for offering an alternative where the law requires one.')],
      ]),
    ]),
    LegalSection('location', 'Location data', [
      LegalBlock.paragraph([LegalSpan('Location data is collected only when the Customer turns on mobile punch, and only from the mobile app.')]),
      LegalBlock.list([
        [LegalSpan('At clock-in and clock-out', bold: true), LegalSpan(', the location is used to confirm the employee is at an approved work location and is saved with the punch.')],
        [LegalSpan('Live location', bold: true), LegalSpan(' is off by default and is turned on by the Customer for individual employees. It is shared only between clock-in and clock-out, stops automatically at clock-out (and at the end of the shift\'s punch window if a clock-out is forgotten), and starts only after the employee has acknowledged a notice in the app. The app never sends live location when the employee is not clocked in.')],
        [LegalSpan('Location data is visible only to the employee\'s team lead and to HR and administrators who manage the employee\'s branch. Every view of a live map or route is recorded in the audit trail.')],
        [LegalSpan('Live-location history is deleted automatically after the retention period the Customer sets (between 30 and 180 days; 90 days by default). Punch locations are kept with the attendance records.')],
        [LegalSpan('Location data is never sold, never used for advertising and not included in standard report exports.')],
      ]),
    ]),
    LegalSection('use', 'How we use information', [
      LegalBlock.list([
        [LegalSpan('To provide the Service: record attendance, calculate hours and lateness, apply shifts, holidays and leave, and produce reports and dashboards.')],
        [LegalSpan('To run approval workflows (leave, corrections, overtime) and send the related notifications.')],
        [LegalSpan('To connect to, synchronise and manage the Customer\'s attendance devices.')],
        [LegalSpan('To keep the Service secure: authenticate users, enforce permissions, detect misuse and keep audit records.')],
        [LegalSpan('To provide support, fix problems and improve the reliability of the Service.')],
        [LegalSpan('To comply with legal obligations.')],
      ]),
    ]),
    LegalSection('legal-bases', 'Legal bases', [
      LegalBlock.paragraph([LegalSpan('Where the law requires a legal basis, the Customer relies on the bases that apply to its relationship with its employees (for example employment contracts, legal obligations, legitimate interests or consent). We process data on the Customer\'s behalf under our agreement with the Customer, and for our own limited purposes (security, support and legal compliance) on the basis of our legitimate interests or legal obligations. We process personal data in line with applicable data protection laws, including the UAE Federal Decree-Law No. 45 of 2021 on the Protection of Personal Data where it applies.')]),
    ]),
    LegalSection('sharing', 'How information is shared', [
      LegalBlock.paragraph([LegalSpan('We do not sell personal information and we do not use it for advertising.')]),
      LegalBlock.list([
        [LegalSpan('Within the Customer\'s organisation', bold: true), LegalSpan(', according to the roles and permissions the Customer configures (for example HR, branch managers and team leads only see the people they are allowed to see).')],
        [LegalSpan('Service providers', bold: true), LegalSpan(' who help us operate the Service, such as our hosting provider (${Legal.hostingRegion}) and, when enabled, our email provider. They may only use the data to provide their service to us and must protect it.')],
        [LegalSpan('Legal reasons', bold: true), LegalSpan(', when required by law, court order or a competent authority, or to protect the rights, safety and security of our users or the Service.')],
        [LegalSpan('Business transfers', bold: true), LegalSpan(', if the Service is transferred as part of a merger or acquisition, in which case this policy continues to apply.')],
      ]),
    ]),
    LegalSection('transfers', 'Where data is stored', [
      LegalBlock.paragraph([LegalSpan('The Service is hosted with ${Legal.hostingRegion}. If personal data is transferred to another country, we make sure the transfer is permitted by applicable law and that appropriate safeguards are in place.')]),
    ]),
    LegalSection('retention', 'How long we keep information', [
      LegalBlock.list([
        [LegalSpan('Customer data is kept for as long as the Customer uses the Service, or as instructed by the Customer.')],
        [LegalSpan('When a Customer\'s agreement ends, its data is deleted or returned within a reasonable period, unless the law requires us to keep it longer.')],
        [LegalSpan('Live-location history is deleted automatically after the retention period set by the Customer (30–180 days).')],
        [LegalSpan('Security and audit records are kept for as long as needed to protect the Service and meet legal obligations.')],
      ]),
    ]),
    LegalSection('security', 'How we protect information', [
      LegalBlock.list([
        [LegalSpan('Encrypted connections (HTTPS) between your browser and the Service.')],
        [LegalSpan('Passwords stored as secure one-way hashes; sign-in sessions that can be revoked.')],
        [LegalSpan('Role-based access, with access limited to each user\'s company, branches and team.')],
        [LegalSpan('Audit records of administrative actions, and protections against excessive or abusive requests.')],
        [LegalSpan('Separation of each Customer\'s data from other Customers\' data.')],
      ]),
    ]),
    LegalSection('cookies', 'Cookies and local storage', [
      LegalBlock.paragraph([LegalSpan('The Service does not use advertising or tracking cookies and does not include third-party analytics. It stores your sign-in session tokens in your browser\'s local storage so that you stay signed in. Signing out removes them.')]),
    ]),
    LegalSection('rights', 'Your rights', [
      LegalBlock.paragraph([LegalSpan('Depending on the law that applies to you, you may have the right to access, correct or delete your personal data, to object to or restrict certain processing, to withdraw consent, and to receive a copy of your data.')]),
      LegalBlock.paragraph([LegalSpan('Employees should send requests to their employer, who controls their data in the Service. Customer administrators and others can contact us at '), LegalSpan('${Legal.privacyEmail}', email: Legal.privacyEmail), LegalSpan('. You may also have the right to complain to your data protection authority.')]),
    ]),
    LegalSection('children', 'Children', [
      LegalBlock.paragraph([LegalSpan('The Service is intended for use by organisations and their workforce. It is not directed at children.')]),
    ]),
    LegalSection('changes', 'Changes to this policy', [
      LegalBlock.paragraph([LegalSpan('We may update this policy from time to time. The “Last updated” date at the top shows when it was last changed. If changes are significant, we will let Customers know in advance.')]),
    ]),
    LegalSection('contact', 'Contact us', [
      LegalBlock.paragraph([LegalSpan('${Legal.legalEntity}, ${Legal.address}. Privacy questions and requests: '), LegalSpan('${Legal.privacyEmail}', email: Legal.privacyEmail), LegalSpan('.')]),
    ]),
  ],
);

const termsOfService = LegalDoc(
  title: 'Terms of Service',
  updated: Legal.termsUpdated,
  otherRoute: '/privacy',
  otherLabel: 'Privacy Policy',
  intro: [
    LegalBlock.paragraph([LegalSpan('Please read these Terms carefully. They set out the rules for using ${Legal.product} and the responsibilities of ${Legal.brand}, our Customers and their Users.')]),
  ],
  sections: [
    LegalSection('agreement', 'Agreement to these terms', [
      LegalBlock.paragraph([LegalSpan('These Terms of Service (“Terms”) govern access to and use of ${Legal.product} (the “Service”), provided by ${Legal.legalEntity} (“${Legal.brand}”, “we”, “us”).')]),
      LegalBlock.paragraph([LegalSpan('By signing in to or using the Service you agree to these Terms. If you use the Service on behalf of an organisation, you confirm that you are authorised to accept these Terms for it. Where an organisation has a separate signed agreement with us, that agreement takes precedence over these Terms if they conflict.')]),
    ]),
    LegalSection('definitions', 'Definitions', [
      LegalBlock.list([
        [LegalSpan('Customer', bold: true), LegalSpan(': the organisation (usually an employer) that subscribes to the Service.')],
        [LegalSpan('User', bold: true), LegalSpan(': anyone the Customer allows to use the Service, including administrators, HR staff, team leads and employees using the employee portal.')],
        [LegalSpan('Customer Data', bold: true), LegalSpan(': data entered into or collected by the Service for the Customer, including employee, attendance, leave and biometric data.')],
      ]),
    ]),
    LegalSection('accounts', 'Accounts and access', [
      LegalBlock.list([
        [LegalSpan('Customer administrators create and manage User accounts and decide what each User can access.')],
        [LegalSpan('Keep your sign-in details confidential and do not share accounts. You are responsible for activity under your account.')],
        [LegalSpan('Tell your administrator, or us at '), LegalSpan('${Legal.contactEmail}', email: Legal.contactEmail), LegalSpan(', straight away if you suspect unauthorised access.')],
        [LegalSpan('We may require password changes or suspend access to protect an account or the Service.')],
      ]),
    ]),
    LegalSection('customer-responsibilities', 'Customer responsibilities', [
      LegalBlock.list([
        [LegalSpan('Make sure there is a lawful basis for collecting and using Customer Data, and give Users and employees the notices the law requires.')],
        [LegalSpan('Biometric data:', bold: true), LegalSpan(' inform employees and obtain any consent required by law before enrolling fingerprints or faces, and provide an alternative where the law requires one.')],
        [LegalSpan('Keep Customer Data accurate, including schedules, shifts, holidays and attendance rules configured in the Service.')],
        [LegalSpan('Location data:', bold: true), LegalSpan(' use mobile punch and live location only for a legitimate business purpose and only for roles that need it, inform employees beforehand, and comply with the employment and data protection laws that apply to monitoring.')],
        [LegalSpan('Install, secure and maintain attendance devices and their network connections, and register only devices the Customer controls.')],
        [LegalSpan('Make sure Users comply with these Terms.')],
      ]),
    ]),
    LegalSection('acceptable-use', 'Acceptable use', [
      LegalBlock.paragraph([LegalSpan('You must not, and must not allow others to:')]),
      LegalBlock.list([
        [LegalSpan('submit false attendance records, impersonate an attendance device, fake a phone\'s location, or tamper with punches, devices or reports;')],
        [LegalSpan('access or try to access data, accounts or systems you are not authorised to use;')],
        [LegalSpan('disrupt, overload or interfere with the Service or its security, or probe it for vulnerabilities without our written permission;')],
        [LegalSpan('copy, modify, reverse engineer or resell the Service, except as the law expressly allows;')],
        [LegalSpan('use the Service to break the law or to infringe anyone\'s rights.')],
      ]),
    ]),
    LegalSection('customer-data', 'Customer Data', [
      LegalBlock.paragraph([LegalSpan('The Customer owns its Customer Data. The Customer grants us the rights needed to host, process and display Customer Data in order to provide, secure and support the Service. We handle personal data as described in our '), LegalSpan('Privacy Policy', route: '/privacy'), LegalSpan('.')]),
      LegalBlock.paragraph([LegalSpan('We do not sell Customer Data or use it for advertising.')]),
    ]),
    LegalSection('attendance-results', 'Attendance calculations and reports', [
      LegalBlock.paragraph([LegalSpan('The Service calculates attendance, working hours, lateness, overtime and related figures from the punches, schedules and rules the Customer provides. Results depend on that information being complete and correct, and on devices recording time accurately. Phone locations depend on GPS accuracy and cannot be guaranteed to be free of manipulation; the Service flags suspicious mobile punches for review. The Customer is responsible for reviewing results before relying on them for payroll, disciplinary or other employment decisions.')]),
    ]),
    LegalSection('availability', 'Availability, changes and support', [
      LegalBlock.list([
        [LegalSpan('We aim to keep the Service available and reliable, but it may occasionally be unavailable for maintenance, updates or reasons outside our control.')],
        [LegalSpan('We may improve, change or retire features. We will not materially reduce core functionality during a paid subscription period without notice.')],
        [LegalSpan('Support is available at '), LegalSpan('${Legal.contactEmail}', email: Legal.contactEmail), LegalSpan(', or as set out in the Customer\'s agreement.')],
      ]),
    ]),
    LegalSection('fees', 'Fees', [
      LegalBlock.paragraph([LegalSpan('Fees, billing periods and payment terms are set out in the Customer\'s order or agreement with us. Unless stated otherwise, fees are exclusive of applicable taxes.')]),
    ]),
    LegalSection('confidentiality', 'Confidentiality', [
      LegalBlock.paragraph([LegalSpan('Each party will keep the other\'s confidential information secret and use it only for the purposes of the Service, except where disclosure is required by law.')]),
    ]),
    LegalSection('ip', 'Intellectual property', [
      LegalBlock.paragraph([LegalSpan('The Service, including its software, design and content (excluding Customer Data), belongs to ${Legal.brand} and its licensors. These Terms give the Customer and its Users a limited, non-exclusive, non-transferable right to use the Service during the subscription. No other rights are granted.')]),
    ]),
    LegalSection('termination', 'Suspension and termination', [
      LegalBlock.list([
        [LegalSpan('We may suspend access if needed to protect the Service or other customers, or if these Terms are seriously breached, and will restore access once the issue is resolved.')],
        [LegalSpan('Either party may end the subscription as set out in the Customer\'s agreement.')],
        [LegalSpan('After termination, the Customer may request an export of its Customer Data for a reasonable period, after which the data is deleted, unless the law requires us to keep it.')],
      ]),
    ]),
    LegalSection('warranties', 'Disclaimers', [
      LegalBlock.paragraph([LegalSpan('Apart from the commitments expressly made in these Terms or the Customer\'s agreement, the Service is provided “as is” and “as available”. To the extent the law allows, we disclaim all other warranties, including warranties of merchantability, fitness for a particular purpose and non-infringement.')]),
    ]),
    LegalSection('liability', 'Limitation of liability', [
      LegalBlock.paragraph([LegalSpan('To the extent the law allows, neither party is liable for indirect, incidental, special or consequential losses, or for loss of profits, revenue or data, and our total liability arising from the Service is limited to the fees paid by the Customer for the Service in the twelve months before the event giving rise to the claim. Nothing in these Terms limits liability that cannot be limited by law.')]),
    ]),
    LegalSection('indemnity', 'Indemnity', [
      LegalBlock.paragraph([LegalSpan('The Customer will defend and indemnify us against claims arising from Customer Data, from the Customer\'s failure to obtain notices or consents required by law (including for biometric data), or from use of the Service in breach of these Terms.')]),
    ]),
    LegalSection('changes', 'Changes to these terms', [
      LegalBlock.paragraph([LegalSpan('We may update these Terms from time to time. The “Last updated” date shows when they last changed. For significant changes we will give reasonable notice. Continuing to use the Service after changes take effect means you accept the updated Terms.')]),
    ]),
    LegalSection('law', 'Governing law', [
      LegalBlock.paragraph([LegalSpan('These Terms are governed by ${Legal.governingLaw}. Disputes will be resolved by ${Legal.courts}, unless the Customer\'s agreement says otherwise.')]),
    ]),
    LegalSection('contact', 'Contact us', [
      LegalBlock.paragraph([LegalSpan('${Legal.legalEntity}, ${Legal.address}. Email: '), LegalSpan('${Legal.contactEmail}', email: Legal.contactEmail), LegalSpan('.')]),
    ]),
  ],
);
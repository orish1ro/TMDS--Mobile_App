// Update this content when the app logic changes.

class HelpGuideSection {
  const HelpGuideSection({
    required this.title,
    required this.purpose,
    required this.steps,
    this.tip,
  });

  final String title;
  final String purpose;
  final List<String> steps;
  final String? tip;
}

class HelpFaqItem {
  const HelpFaqItem({
    required this.topic,
    required this.question,
    required this.answer,
  });

  final String topic;
  final String question;
  final String answer;
}

class HelpStatusEntry {
  const HelpStatusEntry({
    required this.status,
    required this.meaning,
  });

  final String status;
  final String meaning;
}

abstract final class HelpContent {
  static const String appName = 'TMDS';
  static const String shopName = 'Tony Marapao Car Detailing Management System';
  static const String appVersion = 'Version 1.0.0';
  static const String shopSupportContact =
      'Shop Admin • Contact your shop administrator for account or device support.';

  static const List<String> gettingStartedSteps = [
    'Sign in with your admin email and password.',
    'Open Add Service from the side menu to review or add your standard detailing services and prices.',
    'Tap the center + button to create a new booking with customer, vehicle, service, and worker details.',
    'Open the Payments tab to record Cash, GCash, Maya, or Bank Transfer payments and view receipts.',
    'Open Reports from the More tab (or side menu on wide screens) to review collected payments and completed services by date range.',
  ];

  static const List<HelpGuideSection> userGuideSections = [
    HelpGuideSection(
      title: 'Home (Dashboard)',
      purpose: 'See pending jobs, working jobs, balance due, revenue collected, and bookings that need attention.',
      steps: [
        'Tap New booking at the top to create a new customer booking.',
        'Check the three number cards (Pending, Working, Balance due) and tap any card to jump straight to that list.',
        'Review Needs attention for unpaid or pending bookings, or tap See all to open Bookings.',
      ],
    ),
    HelpGuideSection(
      title: 'Bookings',
      purpose: 'Create, search, filter, edit, and manage active customer vehicle bookings.',
      steps: [
        'Tap the center New (+) button (or New booking on wide screens) to start a 2-step booking.',
        'On Step 1, enter Customer full name, Phone number, vehicle details, and tap Next step (or Save when editing an existing booking).',
        'On Step 2, tap Add service, then tap Add Service in the sheet to pick a service, set its price, assign a worker, and enter any down payment.',
        'Tap Save booking to store the booking, or tap a booking card\'s More button to View details, Edit booking, or Cancel booking.',
      ],
      tip:
          'Paying at least 50% of the total automatically moves a Pending booking to Working.',
    ),
    HelpGuideSection(
      title: 'Payments',
      purpose: 'Track balances, record full or partial payments, view e-receipts, and archive paid bookings.',
      steps: [
        'Filter bookings using All, Paid, Partial, or Unpaid.',
        'Tap Record payment on a booking with a remaining balance, choose Half or Full balance (or type an amount), select Cash, GCash, Maya, or Bank Transfer, and tap Confirm payment.',
        'Tap More on a payment card to View receipt or Archive booking.',
      ],
      tip: 'You cannot record a payment higher than the remaining balance.',
    ),
    HelpGuideSection(
      title: 'Service catalog',
      purpose: 'Maintain your master list of services, categories, and default prices.',
      steps: [
        'Open Service catalog (Add Service) from the More tab to view your catalog.',
        'Tap Add Service to create a new service with a name, default price, category, and optional description.',
        'Tap any service card or its menu icon to Edit, Deactivate, or Reactivate it.',
      ],
    ),
    HelpGuideSection(
      title: 'Employees',
      purpose: 'Manage crew members, track 40% service commissions, and record cash advances or payouts.',
      steps: [
        'Filter crew by role or tap Add Employee to add a new worker.',
        'Tap an employee card to expand their Earnings, Unpaid, CA Balance, and Paid totals.',
        'Tap Cash advance to record an advance (which increases CA Balance), or Record payout to mark unpaid jobs as paid and optionally deduct from CA Balance.',
      ],
      tip:
          'When a Completed or Released booking has a zero balance and every assigned employee has been paid their commission, the booking is archived automatically.',
    ),
    HelpGuideSection(
      title: 'Material records',
      purpose: 'Log shop supply purchases, included items, and optional receipt photos.',
      steps: [
        'Open Material Records from the side menu and tap Add Material Record.',
        'Enter the Receipt / Record Name, Overall Price, Supplier (Optional), and Products Included.',
        'Tap Choose receipt to attach a photo from your device, then tap Save Material Record.',
        'Tap More on a material record to Edit or Void record with a reason, or switch to the Voided filter to review voided records.',
      ],
      tip:
          'Receipt photos are stored on the device where they were added and show a placeholder icon on web.',
    ),
    HelpGuideSection(
      title: 'Archives',
      purpose: 'Review archived bookings, payments, and employee payouts, or restore archived bookings.',
      steps: [
        'Switch between Customer & Services, Payments, and Employee Payouts at the top.',
        'Filter by Today, This Week, This Month, or pick a custom date range.',
        'Tap Restore on an archived booking to return it to active records.',
      ],
      tip:
          'Archived bookings and employee payouts stay safely stored in Archives for your records.',
    ),
    HelpGuideSection(
      title: 'Reports',
      purpose: 'Review service counts, completed jobs, collected revenue, and material totals.',
      steps: [
        'Open Reports from the side menu.',
        'Tap a quick preset (Last 7 Days, Last 30 Days, This Month, All Time) or tap the date card to pick a custom range.',
        'Review Total services, Completed, Collected, Materials Value, and Payment collections below.',
      ],
      tip:
          'Good to know: the date filter applies to bookings (created or completed dates), not to materials. Materials Value is based on your material records.',
    ),
    HelpGuideSection(
      title: 'Profile & Settings',
      purpose: 'View account info, adjust text size, change your password, or log out.',
      steps: [
        'Tap your profile card at the top of the More tab to view admin details or tap Edit profile to update the name, email, and phone shown on the screen while it is open.',
        'Open Settings from the More tab to choose your Text size (Normal, Large, or Extra large) or Change Password (requires your current password).',
        'Tap Log out in the More tab, side menu, Profile, or Settings to sign out.',
      ],
      tip:
          'Profile edits only change the details shown while the Profile screen is open and are not saved.',
    ),
    HelpGuideSection(
      title: 'User Management',
      purpose: 'Admins can create staff accounts and control which modules each user can view or edit.',
      steps: [
        'Open User Management from the More tab (or side menu on wide screens).',
        'Tap Add user, enter email, password, display name, and choose Admin or Staff.',
        'For Staff users, set each module to None (hidden), View (read only), or Edit (full actions), or tap a quick preset.',
        'Tap any user row to edit their display name, role, Active status, or module permissions.',
      ],
      tip:
          'Admins always have full access to every module, and you cannot demote or deactivate your own admin account.',
    ),
    HelpGuideSection(
      title: 'Entering information correctly',
      purpose: 'Required markers, format rules, duplicate checks, and upload limits.',
      steps: [
        'Required vs. optional fields: Fields marked with * are required before saving. Fields labeled (Optional) can be left blank.',
        'Phone numbers: Enter a valid Philippine mobile number starting with 09 (11 digits, e.g. 0917 123 4567) or +63 9 (12 digits, e.g. +63 917 123 4567). Employee and profile phone fields are optional—leave them blank if not needed.',
        'Names & duplicates: Enter 2 to 60 characters using letters, spaces, periods, hyphens, or apostrophes (at least two letters). Extra spaces are cleaned up automatically. Employee names must be unique, master service names must be unique within the same category, and product names cannot repeat in the same material record.',
        'Passwords: New passwords must be at least 8 characters, differ from your current password, include an uppercase letter, a lowercase letter, a number, and a symbol, and cannot match your email or common weak passwords.',
        'Plate numbers: Optional. When entered, use a Philippine plate format (spaces/dashes ignored): ABC 123 or ABC 1234, or motorcycle styles 123 ABC or 1234 AB.',
        'Payments & downpayments: Downpayment is optional (blank counts as ₱0) and cannot exceed the total due. Payments and job commission shares cannot exceed the remaining balance or service price.',
        'Receipt photos: Optional. Only image files (JPG, JPEG, PNG, WEBP, or HEIC) up to 5 MB are accepted.',
      ],
      tip:
          'Existing records with older formatting still open normally—you will only be asked to update a field if you edit and save it.',
    ),
  ];

  static const List<HelpFaqItem> faqItems = [
    HelpFaqItem(
      topic: 'Account & login',
      question: 'How does "Save & Autofill" work on Sign In?',
      answer:
          'When Save & Autofill is checked, TMDS remembers your email address on this device. Your password is not saved by the app; your device or browser autofill handles passwords.',
    ),
    HelpFaqItem(
      topic: 'Account & login',
      question: 'What happens if I use Forgot password?',
      answer:
          'Enter your email address and tap Send reset link. If the request succeeds you will see a confirmation, and if the email is registered a reset link is sent. If it fails, an error explains why.',
    ),
    HelpFaqItem(
      topic: 'Account & login',
      question: 'How do I change my password?',
      answer:
          'Open Settings and tap Change Password. Enter your current password (verified first) and a new password of at least 8 characters with an uppercase letter, a lowercase letter, a number, and a symbol.',
    ),
    HelpFaqItem(
      topic: 'Bookings',
      question: 'Why can\'t I move a booking to Working?',
      answer:
          'A booking can only move to Working after at least 50% of the total service amount has been paid.',
    ),
    HelpFaqItem(
      topic: 'Bookings',
      question: 'When can I mark a vehicle as Released?',
      answer:
          'A vehicle can be marked Released only when its remaining balance is ₱0. Releasing a vehicle also moves it to Archives. Once Released, it cannot return to Completed or Working.',
    ),
    HelpFaqItem(
      topic: 'Bookings',
      question: 'What fields are required when adding a booking?',
      answer:
          'You must enter Customer full name, Phone number, custom make or model if Other is selected, and at least one service.',
    ),
    HelpFaqItem(
      topic: 'Payments',
      question: 'Why can\'t I record a payment higher than the balance?',
      answer:
          'TMDS blocks payments larger than the remaining balance to prevent overpayments. Use the Full balance button or enter an amount up to the balance shown.',
    ),
    HelpFaqItem(
      topic: 'Payments',
      question: 'Which payment methods are supported?',
      answer:
          'You can record payments using Cash, GCash, Maya, or Bank Transfer, with optional notes.',
    ),
    HelpFaqItem(
      topic: 'Payments',
      question: 'Where do I view a customer\'s receipt?',
      answer:
          'Go to the Payments tab and tap Receipt on the booking card to view the e-receipt and payment history.',
    ),
    HelpFaqItem(
      topic: 'Employees & payouts',
      question: 'How is an employee\'s commission computed?',
      answer:
          'Each service defaults to a 40% commission for the assigned worker, unless a custom employee share was set on that service.',
    ),
    HelpFaqItem(
      topic: 'Employees & payouts',
      question: 'How do cash advances and deductions work?',
      answer:
          'Giving a cash advance increases the employee\'s CA Balance. When you record a commission payout, you can deduct up to the current CA Balance from the payout.',
    ),
    HelpFaqItem(
      topic: 'Archives',
      question: 'What happens when I archive a booking from Payments?',
      answer:
          'One rule applies everywhere: a booking can be archived when its balance is ₱0 and its status is Completed or Released. From Payments, tap More > Archive booking and confirm.',
    ),
    HelpFaqItem(
      topic: 'Archives',
      question: 'When does a booking archive automatically?',
      answer:
          'After you record an employee payout, any affected booking that is Completed or Released, has a zero balance, and has all assigned service commissions paid is archived automatically.',
    ),
    HelpFaqItem(
      topic: 'Archives',
      question: 'Can I restore an archived booking?',
      answer:
          'Yes. Open Archives, find the booking, and tap Restore to move it back to the active list. Archived employee payouts cannot be restored.',
    ),
    HelpFaqItem(
      topic: 'Materials',
      question: 'Why does a material receipt show a placeholder icon on web?',
      answer:
          'Receipt photos are saved on the phone where they were attached, so they are not visible on other devices or on web.',
    ),
    HelpFaqItem(
      topic: 'Reports',
      question: 'Why are my reports empty for a selected date range?',
      answer:
          'Revenue counts payments whose date falls inside your selected date range, and Materials spend counts records purchased in that range. Tap All Time to see everything.',
    ),
    HelpFaqItem(
      topic: 'Account & login',
      question: 'Why can\'t I open a module?',
      answer:
          'Staff accounts only see modules granted by an Admin (View or Edit). If a module is hidden or shows View only, ask your admin to update your permissions in User Management.',
    ),
  ];

  static const List<HelpStatusEntry> statusGlossary = [
    HelpStatusEntry(
      status: 'Pending',
      meaning: 'Booking is saved, but less than 50% of the total has been paid.',
    ),
    HelpStatusEntry(
      status: 'Working',
      meaning: 'At least 50% down payment is paid and work is underway.',
    ),
    HelpStatusEntry(
      status: 'Completed',
      meaning: 'Detailing work is finished and awaiting final payment or release.',
    ),
    HelpStatusEntry(
      status: 'Released',
      meaning: 'The vehicle was handed over to the customer; requires a zero balance. Releasing moves the booking to Archives.',
    ),
    HelpStatusEntry(
      status: 'Paid',
      meaning: 'The full booking balance has been paid (₱0 remaining).',
    ),
    HelpStatusEntry(
      status: 'Partial',
      meaning: 'Some payment has been recorded, with a remaining balance due.',
    ),
    HelpStatusEntry(
      status: 'Unpaid',
      meaning: 'No payment has been recorded yet (₱0 paid).',
    ),
    HelpStatusEntry(
      status: 'Archived',
      meaning: 'Moved out of active lists into Archives; bookings can be restored.',
    ),
  ];
}

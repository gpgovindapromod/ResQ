import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Synchronous, zero-file-I/O localization engine with key lookup, exact phrase mapping,
/// dynamic pattern templates, and term fallback so existing and future UI strings work offline.
class AppLocalizations {
  final Locale locale;

  const AppLocalizations(this.locale);

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations) ??
        const AppLocalizations(Locale('en'));
  }

  static const LocalizationsDelegate<AppLocalizations> delegate = _AppLocalizationsDelegate();

  bool get isMalayalam => locale.languageCode == 'ml';

  /// Translates legacy snake_case [key] strings cleanly without reading external JSON files.
  String translate(String key) {
    final enText = _enKeys[key];
    if (!isMalayalam) return enText ?? key;
    return _mlKeys[key] ?? (enText != null ? tr(enText) : key);
  }

  /// Translates any English UI string [text] (static phrases, dynamic templates, or fallback terms).
  String tr(String text) {
    if (!isMalayalam || text.isEmpty) return text;

    final exact = _mlPhrases[text];
    if (exact != null) return exact;

    final dynamicMatch = _translateDynamicPattern(text);
    if (dynamicMatch != null) return dynamicMatch;

    return _translateByTerms(text);
  }

  static final RegExp _reOpenCamps = RegExp(r'^(\d+)\s+open relief camps near Kollam$');
  static final RegExp _reModules = RegExp(r'^(\d+)\s+Modules$');
  static final RegExp _reActions = RegExp(r'^(\d+)\s+Actions$');
  static final RegExp _reStepOf = RegExp(r'^Step\s+(\d+)\s+of\s+(\d+)$');
  static final RegExp _reContinueAs = RegExp(r'^Continue as\s+(.+)$');
  static final RegExp _reActiveRole = RegExp(r'^Active Role:\s+(.+)$');
  static final RegExp _reCmdHub = RegExp(r'^(.+)\s+Command Hub$');
  static final RegExp _reOfflineData = RegExp(r'^Offline • Data from\s+(.+)$');
  static final RegExp _reUpdatedAt = RegExp(r'^Updated\s+(.+)$');
  static final RegExp _reOfflineSaved = RegExp(r'^Offline mode • (\d+) report\(s\) saved offline$');
  static final RegExp _reReadySync = RegExp(r'^(\d+) offline report\(s\) ready to sync$');
  static final RegExp _rePriorityIncidents = RegExp(r'^(\d+) priority incidents awaiting action$');
  static final RegExp _reFieldTasks = RegExp(r'^(\d+) field tasks • (.+)$');
  static final RegExp _reFloodAdvisories = RegExp(r'^(\d+) flood & road advisories$');
  static final RegExp _reKeralaCampaigns = RegExp(r'^(\d+) Kerala campaigns with audit logs$');
  static final RegExp _reActiveCamps = RegExp(r'^(\d+) active incidents • (\d+) camps managed$');
  static final RegExp _reNextTask = RegExp(r'^Next task:\s+(.+?)\s+\((.+)\)$');
  static final RegExp _reArriveAt = RegExp(r'^Arrive at\s+(.+)$');
  static final RegExp _reDialing = RegExp(r'^Dialing\s+(.+?)\s+\((.+)\)\.\.\.$');
  static final RegExp _reMinMatch = RegExp(r'^(\d+)\s+min$');
  static final RegExp _reKmMatch = RegExp(r'^([\d.]+)\s+km$');
  static final RegExp _reRaisedOf = RegExp(r'^(.+?)\s+raised of\s+(.+)$');
  static final RegExp _reDonorsCount = RegExp(r'^(\d+)\s+donors$');
  static final RegExp _rePledgeBtn = RegExp(r'^Pledge\s+(.+)$');
  static final RegExp _reMockPledge = RegExp(r'^Pledge of\s+(.+?)\s+recorded for\s+(.+)$');
  static final RegExp _reTaskAccepted = RegExp(r'^Task accepted:\s+(.+)$');
  static final RegExp _reDispatchedTo = RegExp(r'^Dispatched team to\s+(.+)$');
  static final RegExp _reAssignedTo = RegExp(r'^Assigned to:\s+(.+)$');
  static final RegExp _reAssignedLabel = RegExp(r'^Assigned:\s+(.+)$');
  static final RegExp _reOrganiser = RegExp(r'^Organiser:\s+(.+)$');
  static final RegExp _reLastAudited = RegExp(r'^Last audited:\s+(.+)$');
  static final RegExp _reLastAudit = RegExp(r'^Last audit:\s+(.+)$');
  static final RegExp _reNearLocality = RegExp(r'^Near\s+(.+?)\s+\(([\d.]+)\s+km\),\s*Kollam$');
  static final RegExp _rePriorityLabel = RegExp(r'^(\d+)\s+Priority$');

  static final List<(RegExp, String)> _compiledFallbackRules = _fallbackTerms.entries
      .map((e) => (RegExp('\\b${RegExp.escape(e.key)}\\b', caseSensitive: false), e.value))
      .toList(growable: false);

  static String? _translateDynamicPattern(String text) {
    final trimmed = text.trim();

    final openCamps = _reOpenCamps.firstMatch(trimmed);
    if (openCamps != null) {
      return 'കൊല്ലത്തിന് സമീപം ${openCamps.group(1)} തുറന്ന ദുരിതാശ്വാസ ക്യാമ്പുകൾ';
    }

    final modules = _reModules.firstMatch(trimmed);
    if (modules != null) return '${modules.group(1)} സേവനങ്ങൾ';

    final actions = _reActions.firstMatch(trimmed);
    if (actions != null) return '${actions.group(1)} നടപടികൾ';

    final stepOf = _reStepOf.firstMatch(trimmed);
    if (stepOf != null) return 'ഘട്ടം ${stepOf.group(1)} / ${stepOf.group(2)}';

    final continueAs = _reContinueAs.firstMatch(trimmed);
    if (continueAs != null) {
      final roleName = _mlPhrases[continueAs.group(1)!] ?? continueAs.group(1)!;
      return '$roleName ആയി തുടരുക';
    }

    final activeRole = _reActiveRole.firstMatch(trimmed);
    if (activeRole != null) {
      final roleName = _mlPhrases[activeRole.group(1)!] ?? activeRole.group(1)!;
      return 'സജീവ റോൾ: $roleName';
    }

    final cmdHub = _reCmdHub.firstMatch(trimmed);
    if (cmdHub != null) {
      final roleName = _mlPhrases[cmdHub.group(1)!] ?? cmdHub.group(1)!;
      return '$roleName കമാൻഡ് ഹബ്';
    }

    final offlineData = _reOfflineData.firstMatch(trimmed);
    if (offlineData != null) {
      return 'ഓഫ്‌ലൈൻ • ${offlineData.group(1)} മുതലുള്ള വിവരം';
    }

    final updatedAt = _reUpdatedAt.firstMatch(trimmed);
    if (updatedAt != null) {
      return 'പുതുക്കിയത്: ${updatedAt.group(1)}';
    }

    final offlineSaved = _reOfflineSaved.firstMatch(trimmed);
    if (offlineSaved != null) {
      return 'ഓഫ്‌ലൈൻ മോഡ് • ${offlineSaved.group(1)} റിപ്പോർട്ട് സേവ് ചെയ്തു';
    }

    final readySync = _reReadySync.firstMatch(trimmed);
    if (readySync != null) {
      return '${readySync.group(1)} ഓഫ്‌ലൈൻ റിപ്പോർട്ട് സിങ്ക് ചെയ്യാൻ തയ്യാർ';
    }

    final priorityIncidents = _rePriorityIncidents.firstMatch(trimmed);
    if (priorityIncidents != null) {
      return 'നടപടി കാത്തിരിക്കുന്ന ${priorityIncidents.group(1)} അടിയന്തര സംഭവങ്ങൾ';
    }

    final fieldTasks = _reFieldTasks.firstMatch(trimmed);
    if (fieldTasks != null) {
      final status = _mlPhrases[fieldTasks.group(2)!] ?? fieldTasks.group(2)!;
      return '${fieldTasks.group(1)} ഫീൽഡ് ദൗത്യങ്ങൾ • $status';
    }

    final floodAdvisories = _reFloodAdvisories.firstMatch(trimmed);
    if (floodAdvisories != null) {
      return '${floodAdvisories.group(1)} പ്രളയ & റോഡ് മുന്നറിയിപ്പുകൾ';
    }

    final keralaCampaigns = _reKeralaCampaigns.firstMatch(trimmed);
    if (keralaCampaigns != null) {
      return 'ഓഡിറ്റ് ലോഗുകളുള്ള ${keralaCampaigns.group(1)} കേരള ക്യാമ്പെയ്‌നുകൾ';
    }

    final activeCamps = _reActiveCamps.firstMatch(trimmed);
    if (activeCamps != null) {
      return '${activeCamps.group(1)} സജീവ സംഭവങ്ങൾ • ${activeCamps.group(2)} ക്യാമ്പുകൾ';
    }

    final nextTask = _reNextTask.firstMatch(trimmed);
    if (nextTask != null) {
      return 'അടുത്ത ദൗത്യം: ${nextTask.group(1)} (${nextTask.group(2)})';
    }

    final arriveAt = _reArriveAt.firstMatch(trimmed);
    if (arriveAt != null) return '${arriveAt.group(1)}-ൽ എത്തുക';

    final dialing = _reDialing.firstMatch(trimmed);
    if (dialing != null) return 'വിളിക്കുന്നു: ${dialing.group(1)} (${dialing.group(2)})...';

    final minMatch = _reMinMatch.firstMatch(trimmed);
    if (minMatch != null) return '${minMatch.group(1)} മിനിറ്റ്';

    final kmMatch = _reKmMatch.firstMatch(trimmed);
    if (kmMatch != null) return '${kmMatch.group(1)} കി.മീ';

    final raisedOf = _reRaisedOf.firstMatch(trimmed);
    if (raisedOf != null) {
      return '${raisedOf.group(2)} ലക്ഷ്യത്തിൽ ${raisedOf.group(1)} സമാഹരിച്ചു';
    }

    final donorsCount = _reDonorsCount.firstMatch(trimmed);
    if (donorsCount != null) return '${donorsCount.group(1)} ദാതാക്കൾ';

    final pledgeBtn = _rePledgeBtn.firstMatch(trimmed);
    if (pledgeBtn != null) return '${pledgeBtn.group(1)} സംഭാവന ചെയ്യുക';

    final mockPledge = _reMockPledge.firstMatch(trimmed);
    if (mockPledge != null) {
      return '${mockPledge.group(2)}-നായി ${mockPledge.group(1)} രേഖപ്പെടുത്തി';
    }

    final taskAccepted = _reTaskAccepted.firstMatch(trimmed);
    if (taskAccepted != null) return 'ദൗത്യം ഏറ്റെടുത്തു: ${taskAccepted.group(1)}';

    final dispatchedTo = _reDispatchedTo.firstMatch(trimmed);
    if (dispatchedTo != null) return '${dispatchedTo.group(1)}-ലേക്ക് ടീമിനെ അയച്ചു';

    final assignedTo = _reAssignedTo.firstMatch(trimmed);
    if (assignedTo != null) return 'നിയോഗിച്ചത്: ${assignedTo.group(1)}';

    final assignedLabel = _reAssignedLabel.firstMatch(trimmed);
    if (assignedLabel != null) return 'ടീം: ${assignedLabel.group(1)}';

    final organiser = _reOrganiser.firstMatch(trimmed);
    if (organiser != null) return 'സംഘാടകർ: ${organiser.group(1)}';

    final lastAudited = _reLastAudited.firstMatch(trimmed);
    if (lastAudited != null) return 'അവസാന ഓഡിറ്റ്: ${lastAudited.group(1)}';

    final lastAudit = _reLastAudit.firstMatch(trimmed);
    if (lastAudit != null) return 'അവസാന ഓഡിറ്റ്: ${lastAudit.group(1)}';

    final nearLocality = _reNearLocality.firstMatch(trimmed);
    if (nearLocality != null) {
      final place = _mlPhrases['${nearLocality.group(1)!}, Kollam']?.split(',').first ?? nearLocality.group(1)!;
      return '$place-ന് സമീപം (${nearLocality.group(2)} കി.മീ), കൊല്ലം';
    }

    final priorityLabel = _rePriorityLabel.firstMatch(trimmed);
    if (priorityLabel != null) return '${priorityLabel.group(1)} അടിയന്തരം';

    return null;
  }

  static String _translateByTerms(String text) {
    var out = text;
    for (final (pattern, translation) in _compiledFallbackRules) {
      out = out.replaceAllMapped(pattern, (_) => translation);
    }
    return out;
  }

  static const Map<String, String> _enKeys = {
    'app_title': 'ResQ',
    'resq': 'ResQ',
    'current_location': 'Current Location',
    'locating': 'Locating...',
    'good_morning': 'Good morning.',
    'good_afternoon': 'Good afternoon.',
    'good_evening': 'Good evening.',
    'greeting_sub': 'Here is the latest flood & relief status for your area.',
    'flood_risk': 'CURRENT FLOOD RISK',
    'medium_risk': 'MEDIUM',
    'risk_elevated': 'Elevated',
    'risk_desc': 'Stay alert and monitor updates. Water levels in nearby rivers are rising steadily.',
    'view_risk_map': 'View Risk Map',
    'report_incident': 'Report Incident',
    'find_shelter': 'Find Shelter',
    'emergency_contacts': 'Emergency Contacts',
    'latest_alerts': 'Latest Alerts',
    'view_all': 'View All',
    'nearby_shelters': 'Nearby Shelters',
    'road_closure': 'ROAD CLOSURE',
    'alert_desc': 'Munroe Island approach road is flooded; use elevated bypass.',
    'emergency_hotlines': 'Emergency Hotlines',
    'disaster_control': 'Disaster Control Room',
    'ambulance_rescue': 'Ambulance & Rescue',
    'fire_force': 'Fire Force',
    'home': 'Home',
    'map': 'Map',
    'shelters': 'Shelters',
    'report': 'Report',
    'help': 'Help',
    'profile': 'Profile',
    'dark_mode': 'Dark Mode',
    'language': 'Language / ഭാഷ',
    'select_language': 'Select App Language',
    'location_sharing': 'Location Sharing',
    'active_status': 'Active Status',
    'emergency_safety': 'EMERGENCY & SAFETY',
    'app_offline_access': 'APP & OFFLINE ACCESS',
    'shelter_locator': 'Shelter Locator',
    'map_view': 'Map View',
    'search_shelters': 'Search shelters by name, area, or facility...',
    'search_areas': 'Search Kollam areas, shelters, or incidents...',
    'nearest': 'Nearest',
    'available': 'Available',
    'medical': 'Medical',
    'pets': 'Pets',
    'first_aid': 'First Aid',
    'water': 'Water',
    'pets_allowed': 'Pets Allowed',
    'capacity': 'Capacity',
    'away': 'away',
    'view_details': 'View Details',
    'directions': 'Directions',
    'shelter_details': 'Shelter Details',
    'get_directions': 'Get Directions',
    'occupancy_status': 'Occupancy Status',
    'filling_fast': 'Filling Fast',
    'beds': 'beds',
    'available_facilities': 'Available Facilities',
    'food': 'Food',
    'restrooms': 'Restrooms',
    'power': 'Power',
    'wifi': 'Wi-Fi',
    'contact_info': 'Contact Information',
    'critical_alert': 'Access Advisory',
    'navigate_now': 'Navigate Now',
    'standard_layer': 'Standard map layer activated',
    'flood_overlay': 'Flood overlay refreshed',
    'shelters_layer': 'Shelters layer enabled',
    'location_permission_required': 'Location permission required',
    'view_live_map': 'View Live Map',
    'submit_report': 'Submit Report',
    'submit_emergency_report': 'Submit Emergency Report',
    'sending_alert': 'Sending Report...',
    'report_dispatched': 'Report Dispatched',
    'provide_details': 'Select incident type, confirm GPS location, and add notes. Works offline.',
    'incident_type': 'Incident Type',
    'attach_photo': 'Attach Photo',
    'tap_upload_photo': 'Camera photos are automatically geo-tagged with GPS coordinates',
    'camera_geotag': 'Camera (Geo-Tag)',
    'gallery': 'Gallery',
    'geotag_applying': 'Applying GPS geo-tag to camera photo...',
    'geotagged_photo': 'Geo-Tagged Camera Photo',
    'gps_verified': 'GPS Verified',
    'location_fallback': 'Location Fallback',
    'preview_geotagged_photo': 'Geo-Tagged Photo Preview',
    'retake': 'Retake',
    'use_photo': 'Use Photo',
    'discard': 'Discard',
    'update': 'Update',
    'could_not_load_map': 'Could not load GPS map. Tap to retry.',
    'upload_photo': 'Upload Photo',
    'description': 'Description',
    'close': 'Close',
    'password_reset_sent': 'Password reset instructions sent to your email!',
    'send_link': 'Send Link',
    'login': 'Login',
    'sign_up': 'Sign Up',
    'sign_in': 'Sign In',
    'full_name': 'Full Name',
    'email_address': 'Email Address',
    'email_or_phone': 'Email or Phone',
    'password': 'Password',
    'logout': 'Logout',
    'location_disabled': 'Location services are disabled.',
    'location_denied': 'Location permissions are denied.',
    'location_permanently_denied': 'Location permissions are permanently denied.',
    'profile_updated': 'Profile updated successfully!',
    'shelter_details_copied': 'Shelter details for ',
    'copied_to_clipboard': ' copied to clipboard!',
    'sample_address': 'Thevally Road, Kollam, Kerala',
    'sample_phone': '112 / +91 474 2794002',
    'intake_time': 'Intake: 24/7',
    'door_lock_time': 'North gate open around the clock',
    'shelter_critical_alert': 'Please enter via the North Gate near Thevally junction.',
    'forgot_password': 'Forgot Password?',
    'password_reset_instructions_se': 'Password reset instructions sent to your email!',
    'cancel': 'Cancel',
    'enter_your_registered_email_or': 'Enter your registered email or phone number to receive a recovery link.',
    'reset_password': 'Reset Password',
    'access_your_emergency_response': 'Access your Kerala emergency response dashboard.',
    'loading_predictive_models': 'Loading Kerala flood risk & offline maps...',
    'initializing_core_systems': 'INITIALIZING CORE SYSTEMS',
    'predict_respond_recover': 'Predict. Respond. Recover.',
    '1h_ago': '1h ago',
    '10m_ago': '10m ago',
    'emergency_broadcasts': 'Emergency Broadcasts',
    'confirm_logout': 'Confirm Logout',
    'are_you_sure_you_want_to_log_o': 'Are you sure you want to log out of ResQ?',
    'save_changes': 'Save Changes',
    'edit_profile': 'Edit Profile',
  };

  static const Map<String, String> _mlKeys = {
    'app_title': 'ResQ',
    'resq': 'ResQ',
    'current_location': 'നിലവിലെ സ്ഥലം',
    'locating': 'സ്ഥലം കണ്ടെത്തുന്നു...',
    'good_morning': 'സുപ്രഭാതം.',
    'good_afternoon': 'ഉച്ചവന്ദനം.',
    'good_evening': 'സന്ധ്യാവന്ദനം.',
    'greeting_sub': 'നിങ്ങളുടെ പ്രദേശത്തെ ഏറ്റവും പുതിയ വിവരം താഴെ കാണാം.',
    'flood_risk': 'നിലവിലെ വെള്ളപ്പൊക്ക സാധ്യത',
    'medium_risk': 'മിതമായത്',
    'risk_elevated': 'ശ്രദ്ധിക്കുക',
    'risk_desc': 'ജാഗ്രത പാലിക്കുക. സമീപത്തെ പുഴകളിൽ ജലനിരപ്പ് ഉയരുന്നു.',
    'view_risk_map': 'ഭൂപടം കാണുക',
    'report_incident': 'വിവരം അറിയിക്കുക',
    'find_shelter': 'അഭയകേന്ദ്രം',
    'emergency_contacts': 'അടിയന്തര നമ്പറുകൾ',
    'latest_alerts': 'അടിയന്തര മുന്നറിയിപ്പുകൾ',
    'view_all': 'എല്ലാം കാണുക',
    'nearby_shelters': 'അടുത്തുള്ള അഭയകേന്ദ്രങ്ങൾ',
    'road_closure': 'റോഡ് ഗതാഗതം തടസ്സപ്പെട്ടു',
    'alert_desc': 'വെള്ളപ്പൊക്കം കാരണം പ്രധാന റോഡിൽ ഗതാഗത തടസ്സം.',
    'emergency_hotlines': 'അടിയന്തര സഹായ നമ്പറുകൾ',
    'disaster_control': 'ദുരന്തനിവാരണ കൺട്രോൾ റൂം',
    'ambulance_rescue': 'ആംബുലൻസ് & രക്ഷാപ്രവർത്തനം',
    'fire_force': 'ഫയർ ഫോഴ്സ്',
    'home': 'ഹോം',
    'map': 'മാപ്പ്',
    'shelters': 'ഷെൽട്ടറുകൾ',
    'report': 'റിപ്പോർട്ട്',
    'help': 'സഹായം',
    'profile': 'പ്രൊഫൈൽ',
    'dark_mode': 'ഡാർക്ക് മോഡ്',
    'language': 'ഭാഷ / Language',
    'select_language': 'ആപ്പ് ഭാഷ തിരഞ്ഞെടുക്കുക',
    'location_sharing': 'ലൊക്കേഷൻ പങ്കിടൽ',
    'active_status': 'സജീവ അവസ്ഥ',
    'emergency_safety': 'അടിയന്തര സുരക്ഷ',
    'app_offline_access': 'ആപ്പ് & ഓഫ്‌ലൈൻ സൗകര്യം',
    'shelter_locator': 'അഭയകേന്ദ്രം തിരയൽ',
    'map_view': 'മാപ്പ് കാണുക',
    'search_shelters': 'പേരോ സ്ഥലമോ ഉപയോഗിച്ച് അഭയകേന്ദ്രം തിരയുക...',
    'search_areas': 'കൊല്ലം പ്രദേശങ്ങൾ, ഷെൽട്ടറുകൾ തിരയുക...',
    'nearest': 'അടുത്തുള്ളത്',
    'available': 'ലഭ്യമായത്',
    'medical': 'മെഡിക്കൽ',
    'pets': 'വളർത്തുമൃഗങ്ങൾ',
    'first_aid': 'പ്രഥമ ശുശ്രൂഷ',
    'water': 'വെള്ളം',
    'pets_allowed': 'വളർത്തുമൃഗങ്ങളെ അനുവദിക്കുന്നു',
    'capacity': 'ശേഷി',
    'away': 'അകലെ',
    'view_details': 'കൂടുതൽ വിവരങ്ങൾ',
    'directions': 'വഴികാട്ടി',
    'shelter_details': 'അഭയകേന്ദ്രത്തിന്റെ വിവരങ്ങൾ',
    'get_directions': 'വഴി അറിയുക',
    'occupancy_status': 'അധിവാസ നില',
    'filling_fast': 'വേഗം നിറയുന്നു',
    'beds': 'കിടക്കകൾ',
    'available_facilities': 'ലഭ്യമായ സൗകര്യങ്ങൾ',
    'food': 'ഭക്ഷണം',
    'restrooms': 'വിശ്രമമുറികൾ',
    'power': 'വൈദ്യുതി',
    'wifi': 'വൈ-ഫൈ',
    'contact_info': 'ബന്ധപ്പെടാനുള്ള വിവരങ്ങൾ',
    'critical_alert': 'പ്രവേശന നിർദ്ദേശം',
    'navigate_now': 'ഇപ്പോൾ നാവിഗേറ്റ് ചെയ്യുക',
    'standard_layer': 'സ്റ്റാൻഡേർഡ് മാപ്പ് ലെയർ സജീവമാക്കി',
    'flood_overlay': 'വെള്ളപ്പൊക്ക ഓവർലേ പുതുക്കി',
    'shelters_layer': 'ഷെൽട്ടറുകൾ ലെയർ സജീവമാക്കി',
    'location_permission_required': 'ലൊക്കേഷൻ അനുമതി ആവശ്യമാണ്',
    'view_live_map': 'തത്സമയ മാപ്പ് കാണുക',
    'submit_report': 'റിപ്പോർട്ട് സമർപ്പിക്കുക',
    'submit_emergency_report': 'അടിയന്തര റിപ്പോർട്ട് സമർപ്പിക്കുക',
    'sending_alert': 'അയയ്ക്കുന്നു...',
    'report_dispatched': 'റിപ്പോർട്ട് അയച്ചു',
    'provide_details': 'സംഭവത്തിന്റെ തരം തിരഞ്ഞെടുത്ത് വിവരങ്ങൾ നൽകുക. ഓഫ്‌ലൈനിലും പ്രവർത്തിക്കും.',
    'incident_type': 'സംഭവത്തിന്റെ തരം',
    'attach_photo': 'ഫോട്ടോ ചേർക്കുക',
    'tap_upload_photo': 'ക്യാമറ ഫോട്ടോകളിൽ GPS ലൊക്കേഷൻ ടാഗ് സ്വയം ചേർക്കും',
    'camera_geotag': 'ക്യാമറ (ജിയോ-ടാഗ്)',
    'gallery': 'ഗാലറി',
    'geotag_applying': 'ക്യാമറ ഫോട്ടോയിൽ GPS ടാഗ് ചേർക്കുന്നു...',
    'geotagged_photo': 'ജിയോ-ടാഗ് ചെയ്ത ഫോട്ടോ',
    'gps_verified': 'GPS സ്ഥിരീകരിച്ചു',
    'location_fallback': 'ഏകദേശ ലൊക്കേഷൻ',
    'preview_geotagged_photo': 'ജിയോ-ടാഗ് ഫോട്ടോ പ്രിവ്യൂ',
    'retake': 'വീണ്ടും എടുക്കുക',
    'use_photo': 'ഈ ഫോട്ടോ ഉപയോഗിക്കുക',
    'discard': 'ഒഴിവാക്കുക',
    'update': 'പുതുക്കുക',
    'could_not_load_map': 'മാപ്പ് ലോഡ് ചെയ്യാനായില്ല. വീണ്ടും ശ്രമിക്കുക.',
    'upload_photo': 'ഫോട്ടോ അപ്‌ലോഡ് ചെയ്യുക',
    'description': 'വിവരണം',
    'close': 'അടയ്ക്കുക',
    'password_reset_sent': 'പാസ്‌വേഡ് പുനഃസജ്ജമാക്കാനുള്ള നിർദ്ദേശങ്ങൾ നിങ്ങളുടെ ഇമെയിലിലേക്ക് അയച്ചു!',
    'send_link': 'ലിങ്ക് അയയ്ക്കുക',
    'login': 'ലോഗിൻ',
    'sign_up': 'സൈൻ അപ്പ്',
    'sign_in': 'ലോഗിൻ ചെയ്യുക',
    'full_name': 'പൂർണ്ണ നാമം',
    'email_address': 'ഇമെയിൽ വിലാസം',
    'email_or_phone': 'ഇമെയിൽ അല്ലെങ്കിൽ ഫോൺ',
    'password': 'പാസ്‌വേഡ്',
    'logout': 'ലോഗൗട്ട്',
    'location_disabled': 'ലൊക്കേഷൻ സേവനങ്ങൾ പ്രവർത്തനരഹിതമാണ്.',
    'location_denied': 'ലൊക്കേഷൻ അനുമതികൾ നിഷേധിച്ചു.',
    'location_permanently_denied': 'ലൊക്കേഷൻ അനുമതികൾ ശാശ്വതമായി നിഷേധിച്ചു.',
    'profile_updated': 'പ്രൊഫൈൽ വിജയകരമായി അപ്‌ഡേറ്റ് ചെയ്‌തു!',
    'shelter_details_copied': 'വിവരങ്ങൾ പകർത്തി: ',
    'copied_to_clipboard': ' ക്ലിപ്പ്ബോർഡിലേക്ക് പകർത്തി!',
    'sample_address': 'തേവള്ളി റോഡ്, കൊല്ലം, കേരളം',
    'sample_phone': '112 / +91 474 2794002',
    'intake_time': 'പ്രവേശനം: 24/7',
    'door_lock_time': 'വടക്കേ കവാടം തുറന്നിരിക്കും',
    'shelter_critical_alert': 'തേവള്ളി ജംഗ്ഷന് സമീപമുള്ള വടക്കേ കവാടം വഴി പ്രവേശിക്കുക.',
    'forgot_password': 'പാസ്‌വേഡ് മറന്നോ?',
    'password_reset_instructions_se': 'പാസ്‌വേഡ് പുനഃസജ്ജമാക്കാനുള്ള നിർദ്ദേശങ്ങൾ അയച്ചു!',
    'cancel': 'റദ്ദാക്കുക',
    'enter_your_registered_email_or': 'റിക്കവറി ലിങ്ക് ലഭിക്കാൻ രജിസ്റ്റർ ചെയ്ത ഇമെയിൽ അല്ലെങ്കിൽ ഫോൺ നൽകുക.',
    'reset_password': 'പാസ്‌വേഡ് പുനഃസജ്ജമാക്കുക',
    'access_your_emergency_response': 'കേരള അടിയന്തര സഹായ ഡാഷ്‌ബോർഡ് തുറക്കുക.',
    'loading_predictive_models': 'കേരള പ്രളയ സാധ്യത & ഓഫ്‌ലൈൻ മാപ്പുകൾ ലോഡ് ചെയ്യുന്നു...',
    'initializing_core_systems': 'സിസ്റ്റം സജ്ജമാക്കുന്നു',
    'predict_respond_recover': 'പ്രവചിക്കുക. പ്രതികരിക്കുക. വീണ്ടെടുക്കുക.',
    '1h_ago': '1 മണിക്കൂർ മുമ്പ്',
    '10m_ago': '10 മിനിറ്റ് മുമ്പ്',
    'emergency_broadcasts': 'അടിയന്തര അറിയിപ്പുകൾ',
    'confirm_logout': 'ലോഗൗട്ട് സ്ഥിരീകരിക്കുക',
    'are_you_sure_you_want_to_log_o': 'ResQ-ൽ നിന്ന് ലോഗൗട്ട് ചെയ്യണമെന്ന് ഉറപ്പാണോ?',
    'save_changes': 'മാറ്റങ്ങൾ സംരക്ഷിക്കുക',
    'edit_profile': 'പ്രൊഫൈൽ തിരുത്തുക',
  };

  static const Map<String, String> _mlPhrases = {
    // Roles
    'Citizen': 'പൗരൻ',
    'Volunteer': 'വളണ്ടിയർ',
    'NGO / Relief': 'എൻ.ജി.ഒ / ദുരിതാശ്വാസം',
    'Authority': 'അധികാരി',
    'Donor': 'ദാതാവ്',
    'Flood alerts, shelters & SOS': 'പ്രളയ മുന്നറിയിപ്പുകൾ, ക്യാമ്പുകൾ & SOS',
    'Field tasks, skills & rapid aid': 'ഫീൽഡ് ദൗത്യങ്ങൾ & അടിയന്തര സഹായം',
    'Camp supplies & team dispatch': 'ക്യാമ്പ് സാധനങ്ങളും ടീം വിന്യാസവും',
    'KSDMA command, incidents & camps': 'KSDMA കമാൻഡ്, സംഭവങ്ങൾ & ക്യാമ്പുകൾ',
    'Verified relief fund contributions': 'പരിശോധിച്ച ദുരിതാശ്വാസ ഫണ്ട് സംഭാവനകൾ',

    // Splash & Onboarding
    'KERALA FLOOD & RELIEF': 'കേരള പ്രളയ & ദുരിതാശ്വാസ ശൃംഖല',
    'ResQ Kerala': 'ResQ കേരളം',
    'Skip': 'ഒഴിവാക്കുക',
    'Next': 'അടുത്തത്',
    'LIVE FORECASTS': 'തത്സമയ പ്രവചനങ്ങൾ',
    'RAPID RESPONSE': 'വേഗത്തിലുള്ള പ്രതികരണം',
    'PERSONALIZED HUB': 'വ്യക്തിഗത ഹബ്',
    'WHAT YOU CAN DO': 'നിങ്ങൾക്ക് ചെയ്യാനാകുന്നത്',
    'Kerala Flood Risk & Live Alerts': 'കേരള പ്രളയ സാധ്യത & തത്സമയ മുന്നറിയിപ്പുകൾ',
    'Check AI-assisted flood risk zones, KSDMA advisories, and blocked roads across your district — even offline.':
        'ജില്ലയിലെ പ്രളയ സാധ്യതാ മേഖലകളും KSDMA നിർദ്ദേശങ്ങളും റോഡ് തടസ്സങ്ങളും ഓഫ്‌ലൈനായും പരിശോധിക്കുക.',
    'Shelters, Reporting & 2-Tap SOS': 'ക്യാമ്പുകൾ, റിപ്പോർട്ടിംഗ് & 2-ടാപ്പ് SOS',
    'Locate open relief camps with live bed availability, queue incidents offline, and trigger 112 SOS in two taps.':
        'തുറന്ന ദുരിതാശ്വാസ ക്യാമ്പുകൾ കണ്ടെത്തുക, ഓഫ്‌ലൈനിൽ റിപ്പോർട്ട് ചെയ്യുക, 112 SOS വിളിക്കുക.',
    'Choose Your Role in ResQ': 'ResQ-ൽ നിങ്ങളുടെ റോൾ തിരഞ്ഞെടുക്കുക',
    'Tailor your home dashboard and tools for Citizens, Volunteers, NGOs, Authorities, or Donors.':
        'പൗരന്മാർ, വളണ്ടിയർമാർ, എൻ.ജി.ഒ, അധികാരികൾ, ദാതാക്കൾ എന്നിവർക്കായി ഹോം സ്ക്രീൻ ക്രമീകരിക്കുക.',
    'Ashtamudi & basin-level flood outlook': 'അഷ്ടമുടി & നദീതട പ്രളയ നിരീക്ഷണം',
    'Verified KSDMA advisories & road blocks': 'സ്ഥിരീകരിച്ച KSDMA നിർദ്ദേശങ്ങളും റോഡ് തടസ്സങ്ങളും',
    'Cached regional risk updates offline': 'ഓഫ്‌ലൈനിൽ സേവ് ചെയ്ത പ്രളയ വിവരങ്ങൾ',
    'Road-following directions to open camps': 'ക്യാമ്പുകളിലേക്കുള്ള റോഡ് വഴികാട്ടി',
    'GPS-tagged incident queue even without network': 'ഇന്റർനെറ്റില്ലാതെ GPS റിപ്പോർട്ടുകൾ',
    '1-tap SOS dock with 112, 1077 & 108 helplines': '112, 1077, 108 നമ്പറുകളുള്ള 1-ടാപ്പ് SOS',

    // Auth
    'Welcome back': 'വീണ്ടും സ്വാഗതം',
    'Create your ResQ account': 'നിങ്ങളുടെ ResQ അക്കൗണ്ട് നിർമ്മിക്കുക',
    'Account role': 'അക്കൗണ്ട് റോൾ',
    'Change': 'മാറ്റുക',
    'This field is required': 'ഈ വിവരം നിർബന്ധമാണ്',
    'Phone Number': 'ഫോൺ നമ്പർ',
    'Area / Panchayat (Kerala)': 'പ്രദേശം / പഞ്ചായത്ത് (കേരളം)',
    'Continue as Emergency Guest': 'അടിയന്തര അതിഥിയായി തുടരുക',
    'Choose Your Account Role': 'അക്കൗണ്ട് റോൾ തിരഞ്ഞെടുക്കുക',
    'Select Your Role': 'നിങ്ങളുടെ റോൾ തിരഞ്ഞെടുക്കുക',
    'Tailors your dashboard and relief tools.': 'നിങ്ങളുടെ ഡാഷ്‌ബോർഡും സഹായ ഉപകരണങ്ങളും ക്രമീകരിക്കുന്നു.',

    // Risk & Home
    'Low Risk': 'കുറഞ്ഞ സാധ്യത',
    'LOW RISK': 'കുറഞ്ഞ സാധ്യത',
    'Medium Risk': 'മിതമായ സാധ്യത',
    'MEDIUM RISK': 'മിതമായ സാധ്യത',
    'High Risk': 'ഉയർന്ന അപകടസാധ്യത',
    'HIGH RISK': 'ഉയർന്ന അപകടസാധ്യത',
    'Normal': 'സാധാരണം',
    'Elevated': 'ജാഗ്രത',
    'Critical Alert': 'അതീവ ജാഗ്രത',
    'AI-assisted classification, not an exact prediction':
        'AI സഹായത്തോടെയുള്ള വർഗ്ഗീകരണം, കൃത്യമായ പ്രവചനമല്ല',
    'What to do now': 'ഇപ്പോൾ ചെയ്യേണ്ടത്',
    'Keep emergency kit ready': 'അടിയന്തര കിറ്റ് തയ്യാറാക്കി വയ്ക്കുക',
    'Avoid low-lying ferry roads': 'താഴ്ന്ന പ്രദേശങ്ങളിലെ ഫെറി റോഡുകൾ ഒഴിവാക്കുക',
    'Monitor KSDMA advisories daily': 'ദിവസവും KSDMA നിർദ്ദേശങ്ങൾ ശ്രദ്ധിക്കുക',
    'Keep emergency numbers saved offline': 'അടിയന്തര നമ്പറുകൾ ഓഫ്‌ലൈനിൽ സൂക്ഷിക്കുക',
    'Move to nearest open shelter now': 'അടുത്തുള്ള തുറന്ന ക്യാമ്പിലേക്ക് ഉടൻ മാറുക',
    'Switch off mains & keep 112 ready': 'മെയിൻ സ്വിച്ച് ഓഫ് ചെയ്ത് 112 തയ്യാറാക്കുക',
    'Safety Guide': 'സുരക്ഷാ ഗൈഡ്',
    'Live Layers': 'തത്സമയ ലെയറുകൾ',
    'Risk zones, shelters & blocked roads': 'അപകട മേഖലകൾ, ക്യാമ്പുകൾ & അടച്ച റോഡുകൾ',
    'No regional updates': 'പ്രാദേശിക വിവരങ്ങൾ ലഭ്യമല്ല',
    'Pull down to refresh and view flood status.':
        'പ്രളയ വിവരങ്ങൾ കാണാൻ താഴേക്ക് വലിക്കുക അല്ലെങ്കിൽ ഡാറ്റ പുനഃസ്ഥാപിക്കുക.',
    'Kollam — Ashtamudi Basin': 'കൊല്ലം — അഷ്ടമുടി തടം',
    'Kollam – Ashtamudi Basin': 'കൊല്ലം – അഷ്ടമുടി തടം',
    'Kallada river water level is rising steadily after sustained monsoon inflow. Keep emergency kit ready and avoid low-lying ferry roads.':
        'മഴയെത്തുടർന്ന് കല്ലടയാറ്റിലെ ജലനിരപ്പ് ഉയരുന്നു. അടിയന്തര കിറ്റ് തയ്യാറാക്കുക, താഴ്ന്ന ഫെറി റോഡുകൾ ഒഴിവാക്കുക.',
    'Backwater flow is steady across Kollam. Continue regular travel while keeping emergency contacts saved.':
        'കൊല്ലത്തെ ജലപ്രവാഹം സാധാരണ നിലയിലാണ്. അടിയന്തര നമ്പറുകൾ കയ്യിൽ കരുതുക.',
    'Rapid inflow reported along Kallada and Munroe Island belts. Move to higher ground or an open relief camp.':
        'കല്ലട, മൺറോത്തുരുത്ത് മേഖലകളിൽ ജലനിരപ്പ് വേഗത്തിൽ ഉയരുന്നു. ഉയർന്ന സ്ഥലത്തേക്കോ ക്യാമ്പിലേക്കോ മാറുക.',
    'Volunteer Dispatch Ready': 'വളണ്ടിയർ സേവനം തയ്യാർ',
    'NGO Camp Operations': 'എൻ.ജി.ഒ ക്യാമ്പ് ഏകോപനം',
    'KSDMA Incident Command': 'KSDMA കൺട്രോൾ സെന്റർ',
    'Featured Verified Relief Fund': 'പ്രധാന ദുരിതാശ്വാസ ഫണ്ട്',

    // Help Hub
    'Help & Relief Hub': 'സഹായ & ദുരിതാശ്വാസ കേന്ദ്രം',
    'Kollam District Support': 'കൊല്ലം ജില്ലാ സഹായം',
    'Kerala Relief Services': 'കേരള ദുരിതാശ്വാസ സേവനങ്ങൾ',
    'Access open shelters, offline safety guides, verified alerts & relief campaigns.':
        'തുറന്ന ക്യാമ്പുകൾ, ഓഫ്‌ലൈൻ സുരക്ഷാ ഗൈഡുകൾ, മുന്നറിയിപ്പുകൾ എന്നിവ ലഭ്യമാക്കുക.',
    'RELIEF SERVICES': 'ദുരിതാശ്വാസ സേവനങ്ങൾ',
    'Shelter Locator': 'അഭയകേന്ദ്രം തിരയൽ',
    'Health & Flood Safety Guides': 'ആരോഗ്യ & പ്രളയ സുരക്ഷാ ഗൈഡുകൾ',
    'Offline manual': 'ഓഫ്‌ലൈൻ ഗൈഡ്',
    'Cached offline': 'ഓഫ്‌ലൈനിൽ ലഭ്യം',
    'First aid, water safety & electrical precautions':
        'പ്രഥമ ശുശ്രൂഷ, കുടിവെള്ള സുരക്ഷ & വൈദ്യുത മുൻകരുതലുകൾ',
    'Emergency Alerts': 'അടിയന്തര മുന്നറിയിപ്പുകൾ',
    'Verified Relief Donations': 'സ്ഥിരീകരിച്ച ദുരിതാശ്വാസ സംഭാവനകൾ',
    'Audited': 'ഓഡിറ്റ് ചെയ്തത്',
    'Volunteer Onboarding & Task Feed': 'വളണ്ടിയർ രജിസ്ട്രേഷൻ & ദൗത്യങ്ങൾ',
    'NGO Relief Coordination': 'എൻ.ജി.ഒ ദുരിതാശ്വാസ ഏകോപനം',
    'Authority Command Dashboard': 'അധികാരി കമാൻഡ് ഡാഷ്‌ബോർഡ്',
    'Kerala Emergency Helplines': 'കേരള അടിയന്തര ഹെൽപ്പ്‌ലൈനുകൾ',
    '112 SOS • 1077 District Control • 108 Ambulance': '112 SOS • 1077 കൺട്രോൾ റൂം • 108 ആംബുലൻസ്',
    'Available': 'ലഭ്യം',
    'Paused': 'താൽക്കാലികമായി നിർത്തി',

    // SOS & Status Badges
    'Emergency SOS': 'അടിയന്തര SOS',
    'Confirm & Broadcast SOS Now': 'ഇപ്പോൾ SOS സന്ദേശം അയയ്ക്കുക',
    'Sending SOS...': 'SOS അയയ്ക്കുന്നു...',
    'Your SOS Status': 'നിങ്ങളുടെ SOS നില',
    'Emergency Type': 'അടിയന്തര വിഭാഗം',
    'Emergency Details (Optional)': 'അടിയന്തര വിവരങ്ങൾ (ഐച്ഛികം)',
    'People trapped, water level, injuries...': 'കുടുങ്ങിയവർ, ജലനിരപ്പ്, പരിക്കുകൾ...',
    'Not sent — waiting for connection': 'അയച്ചിട്ടില്ല — കണക്ഷനായി കാത്തിരിക്കുന്നു',
    'Sending SOS to emergency desk...': 'കൺട്രോൾ റൂമിലേക്ക് SOS അയയ്ക്കുന്നു...',
    'Sign in required to send cloud SOS': 'ക്ലൗഡ് SOS അയയ്ക്കാൻ ലോഗിൻ ചെയ്യുക',
    'SOS blocked by server': 'സെർവർ SOS തടഞ്ഞു',
    'Open — Awaiting Authority': 'തുറന്നിരിക്കുന്നു — അധികാരിയുടെ നടപടി കാത്തിരിക്കുന്നു',
    'Acknowledged by Authority': 'അധികാരി സ്ഥിരീകരിച്ചു',
    'Rescue Team Dispatched': 'രക്ഷാപ്രവർത്തക സംഘത്തെ അയച്ചു',
    'Rescue In Progress': 'രക്ഷാപ്രവർത്തനം പുരോഗമിക്കുന്നു',
    'Resolved': 'പരിഹരിച്ചു',
    'Cancelled': 'റദ്ദാക്കി',
    'Rescue Needed': 'രക്ഷാപ്രവർത്തനം ആവശ്യമാണ്',
    'Trapped by Flood': 'വെള്ളപ്പൊക്കത്തിൽ കുടുങ്ങി',
    'Medical Emergency': 'മെഡിക്കൽ അടിയന്തരാവസ്ഥ',
    'Building Collapse': 'കെട്ടിടം തകർന്നു',
    'Fire Hazard': 'തീപിടുത്തം',
    'Other Emergency': 'മറ്റ് അടിയന്തരാവസ്ഥ',
    'Go Online & Retry': 'ഓൺലൈനാക്കി വീണ്ടും ശ്രമിക്കുക',
    'Retry Now': 'ഇപ്പോൾ വീണ്ടും ശ്രമിക്കുക',
    'Refresh Status': 'നില പുതുക്കുക',
    'Cancel SOS': 'SOS റദ്ദാക്കുക',
    'Responder': 'രക്ഷാപ്രവർത്തകൻ',
    'Note': 'കുറിപ്പ്',
    'Live': 'തത്സമയം',
    'Share Live GPS': 'തത്സമയ GPS പങ്കിടുക',
    'GPS Shared': 'GPS പങ്കിട്ടു',
    'Alert Family (3)': 'കുടുംബത്തെ അറിയിക്കുക (3)',
    '3 Contacts Alerted': '3 പേരെ അറിയിച്ചു',
    'Direct Kerala Helplines (Tap to Call)': 'നേരിട്ടുള്ള കേരള ഹെൽപ്പ്‌ലൈനുകൾ (വിളിക്കാൻ ടാപ്പ് ചെയ്യുക)',
    'Offline mode • Cached maps & shelters active': 'ഓഫ്‌ലൈൻ മോഡ് • സേവ് ചെയ്ത മാപ്പും ക്യാമ്പുകളും സജീവം',
    'Go Online': 'ഓൺലൈനിലേക്ക്',
    'Sync': 'സിങ്ക്',
    'Verified': 'സ്ഥിരീകരിച്ചത്',
    'Rejected': 'നിരസിച്ചു',
    'Community': 'കമ്മ്യൂണിറ്റി',
    'Unverified': 'സ്ഥിരീകരിക്കാത്തത്',
    'Your Submitted & Queued Reports': 'നിങ്ങളുടെ സമർപ്പിച്ച & കാത്തിരിക്കുന്ന റിപ്പോർട്ടുകൾ',
    'Report Submitted (Pending Review)': 'റിപ്പോർട്ട് സമർപ്പിച്ചു (പരിശോധനയിൽ)',
    'Retry Upload': 'വീണ്ടും അപ്‌ലോഡ് ചെയ്യുക',
    'Submitted': 'സമർപ്പിച്ചു',
    'UnderReview': 'പരിശോധനയിൽ',
    'Dispatched': 'ടീം അയച്ചു',
    'Assigned': 'നിയോഗിച്ചത്',

    // Map & Navigation
    'Nearest open camp': 'അടുത്തുള്ള തുറന്ന ക്യാമ്പ്',
    'Navigate': 'നാവിഗേറ്റ്',
    'Walk': 'നടത്തം',
    'Drive': 'വാഹനം',
    'Steps': 'വഴി ഘട്ടങ്ങൾ',
    'Google Maps': 'ഗൂഗിൾ മാപ്സ്',
    'Turn-by-Turn Directions': 'ഘട്ടം ഘട്ടമായുള്ള വഴികാട്ടി',
    'My Location': 'എന്റെ സ്ഥലം',
    'Risk Zones': 'അപകട മേഖലകൾ',
    'Blocked Roads': 'അടച്ച റോഡുകൾ',
    'Incidents': 'സംഭവങ്ങൾ',

    // Offline & Locality
    'Kollam, Kerala': 'കൊല്ലം, കേരളം',
    'Thevally, Kollam': 'തേവള്ളി, കൊല്ലം',
    'Chinnakada, Kollam': 'ചിന്നക്കട, കൊല്ലം',
    'Kadappakada, Kollam': 'കടപ്പാക്കട, കൊല്ലം',
    'Karicode, Kollam': 'കരിക്കോട്, കൊല്ലം',
    'Chandanathope, Kollam': 'ചന്ദനത്തോപ്പ്, കൊല്ലം',
    'Kundara, Kollam': 'കുണ്ടറ, കൊല്ലം',
    'Anchalummoodu, Kollam': 'അഞ്ചാലുംമൂട്, കൊല്ലം',
    'Ashtamudi Basin, Kollam': 'അഷ്ടമുടി തടം, കൊല്ലം',
    'Sakthikulangara, Kollam': 'ശക്തികുളങ്ങര, കൊല്ലം',
    'Chavara, Kollam': 'ചവറ, കൊല്ലം',
    'Munroe Island, Kollam': 'മൺറോ തുരുത്ത്, കൊല്ലം',
    'Kottiyam, Kollam': 'കൊട്ടിയം, കൊല്ലം',
    'Chathannoor, Kollam': 'ചാത്തന്നൂർ, കൊല്ലം',
    'Paravur, Kollam': 'പരവൂർ, കൊല്ലം',
    'Sasthamkotta, Kollam': 'ശാസ്താംകോട്ട, കൊല്ലം',
    'Karunagappally, Kollam': 'കരുനാഗപ്പള്ളി, കൊല്ലം',
    'Kottarakkara, Kollam': 'കൊട്ടാരക്കര, കൊല്ലം',
    'Punalur, Kollam': 'പുനലൂർ, കൊല്ലം',

    // Common Actions & Alerts
    'Refresh': 'പുതുക്കുക',
    'Retry': 'വീണ്ടും ശ്രമിക്കുക',
    'Saved Offline': 'ഓഫ്‌ലൈനിൽ സേവ് ചെയ്തു',
    'Submit': 'സമർപ്പിക്കുക',
    'Volunteer Hub': 'വളണ്ടിയർ ഹബ്',
    'Health & Safety Guides': 'ആരോഗ്യ & സുരക്ഷാ ഗൈഡുകൾ',
    'Relief Donations': 'ദുരിതാശ്വാസ സംഭാവനകൾ',
    'Authority Dashboard': 'അധികാരി ഡാഷ്‌ബോർഡ്',
    'NGO Relief Command': 'എൻ.ജി.ഒ കൺട്രോൾ റൂം',
    'Account Role & Mode': 'അക്കൗണ്ട് റോളും മോഡും',
    'Preferences & Controls': 'ക്രമീകരണങ്ങൾ',
    'Offline Mode Preview': 'ഓഫ്‌ലൈൻ മോഡ് പ്രിവ്യൂ',
    'ROLE & SIMULATION CONTROLS': 'റോളും സിമുലേഷൻ നിയന്ത്രണങ്ങളും',
    'Active Role': 'സജീവ റോൾ',
    'Simulate Offline Mode': 'ഓഫ്‌ലൈൻ മോഡ് പരീക്ഷണം',
    'Offline banner active • Reports saved locally': 'ഓഫ്‌ലൈൻ ബാനർ സജീവം • റിപ്പോർട്ടുകൾ ഫോണിൽ സേവ് ചെയ്യുന്നു',
    'Online • Real-time sync enabled': 'ഓൺലൈൻ • തത്സമയ സിങ്ക് സജീവം',
    'Flood Risk Preview (Home Hero)': 'പ്രളയ സാധ്യത പ്രിവ്യൂ (ഹോം)',
    'UI State Preview (All Screens)': 'UI അവസ്ഥാ പ്രിവ്യൂ (എല്ലാ പേജുകളും)',
    'Skeleton': 'ലോഡിംഗ്',
    'Empty': 'ശൂന്യം',
    'Error': 'പിശക്',
    'Low': 'കുറഞ്ഞത്',
    'Medium': 'മിതമായത്',
    'High': 'ഉയർന്നത്',
    'Emergency Contacts': 'അടിയന്തര നമ്പറുകൾ',
    '3 Kerala contacts saved': '3 കേരള നമ്പറുകൾ സേവ് ചെയ്തു',
    'Medical & Accessibility Info': 'ആരോഗ്യ & പ്രവേശനക്ഷമത വിവരങ്ങൾ',
    'Light theme active': 'ലൈറ്റ് തീം സജീവം',
    'Dark theme active': 'ഡാർക്ക് തീം സജീവം',
    'Cached Offline Packs': 'സേവ് ചെയ്ത ഓഫ്‌ലൈൻ പാക്കുകൾ',
    'Invalid characters detected': 'അസാധുവായ അക്ഷരങ്ങൾ കണ്ടെത്തി',
    'Enter a valid email or 10-digit phone': 'ശരിയായ ഇമെയിൽ അല്ലെങ്കിൽ 10 അക്ക ഫോൺ നമ്പർ നൽകുക',
    'Password must be at least 6 characters': 'പാസ്‌വേഡ് കുറഞ്ഞത് 6 അക്ഷരങ്ങളായിരിക്കണം',

    // Alerts Screen
    'No alerts match this filter': 'ഈ ഫിൽട്ടറുമായി പൊരുത്തപ്പെടുന്ന മുന്നറിയിപ്പുകളില്ല',
    'Try clearing severity filters or search terms.': 'ഫിൽട്ടറുകൾ നീക്കം ചെയ്ത് വീണ്ടും ശ്രമിക്കുക.',
    'Search alerts by area or keyword...': 'പ്രദേശം അല്ലെങ്കിൽ വാക്ക് തിരയുക...',
    'All': 'എല്ലാം',
    'Moderate': 'മിതമായത്',
    'Advisory': 'നിർദ്ദേശം',
    'No matching alerts': 'സമാന മുന്നറിയിപ്പുകളില്ല',
    'No alerts found for your selected severity or search.': 'തിരഞ്ഞെടുത്ത വിഭാഗത്തിൽ മുന്നറിയിപ്പുകളൊന്നുമില്ല.',
    'Clear Filters': 'ഫിൽട്ടറുകൾ നീക്കുക',
    'HIGH SEVERITY': 'അതീവ ഗൗരവം',
    'MODERATE': 'മിതമായത്',
    'ADVISORY': 'നിർദ്ദേശം',

    // Safety Guides Screen
    'Flood Safety': 'പ്രളയ സുരക്ഷ',
    'Health & Hygiene': 'ആരോഗ്യ & ശുചിത്വം',
    'Electrical & Snakes': 'വൈദ്യുതി & ഇഴജന്തുക്കൾ',
    'No safety guides available': 'സുരക്ഷാ ഗൈഡുകൾ ലഭ്യമല്ല',
    'Offline safety manual cache is currently empty.': 'ഓഫ്‌ലൈൻ സുരക്ഷാ ഗൈഡുകൾ ഇപ്പോൾ ലഭ്യമല്ല.',
    'Search first aid, leptospirosis, electrical...': 'പ്രഥമ ശുശ്രൂഷ, എലിപ്പനി, വൈദ്യുതി തിരയുക...',
    'No matching guides': 'സമാന ഗൈഡുകളൊന്നുമില്ല',
    'Try a different keyword or reset the category filter.': 'മറ്റൊരു വാക്ക് തിരയുക അല്ലെങ്കിൽ ഫിൽട്ടർ മാറ്റുക.',
    'Reset Search': 'തിരയൽ പുനഃസജ്ജമാക്കുക',

    // Volunteer Screen
    'No volunteer tasks right now': 'ഇപ്പോൾ വളണ്ടിയർ ദൗത്യങ്ങളില്ല',
    'All nearby relief tasks are currently covered.': 'അടുത്തുള്ള എല്ലാ സഹായ ദൗത്യങ്ങളും പൂർത്തിയായി.',
    'Availability & Skills': 'ലഭ്യത & കഴിവുകൾ',
    'On Duty — Visible to Kollam DDMA & NGOs': 'ഡ്യൂട്ടിയിൽ — കൊല്ലം DDMA & എൻ.ജി.ഒകൾക്ക് ലഭ്യം',
    'Off Duty — Paused from dispatch': 'ഡ്യൂട്ടിയിലല്ല — താൽക്കാലികമായി നിർത്തി',
    'Registered Skills': 'രജിസ്റ്റർ ചെയ്ത കഴിവുകൾ',
    'Active Field Task Feed': 'സജീവ ഫീൽഡ് ദൗത്യങ്ങൾ',
    'URGENT': 'അടിയന്തരം',
    'PRIORITY': 'മുൻഗണന',
    'Accepted (Tap to Release)': 'ഏറ്റെടുത്തു (ഒഴിവാക്കാൻ ടാപ്പ് ചെയ്യുക)',
    'Accept Task': 'ദൗത്യം ഏറ്റെടുക്കുക',
    'Boat / Logistics': 'ബോട്ട് / ഗതാഗതം',
    'Medical / First Aid': 'മെഡിക്കൽ / പ്രഥമ ശുശ്രൂഷ',
    'Search & Rescue': 'തിരച്ചിൽ & രക്ഷാപ്രവർത്തനം',
    'HAM Radio / Comms': 'ഹാം റേഡിയോ / ആശയവിനിമയം',
    'Shelter Support': 'ക്യാമ്പ് സഹായം',

    // Donations Screen
    'Contribute to Relief': 'ദുരിതാശ്വാസത്തിന് സംഭാവന നൽകുക',
    'Transparency & Audit': 'സുതാര്യത & ഓഡിറ്റ്',
    'No active campaigns': 'സജീവ ക്യാമ്പെയ്‌നുകളില്ല',
    'Verified relief campaigns will appear here.': 'സ്ഥിരീകരിച്ച ദുരിതാശ്വാസ ക്യാമ്പെയ്‌നുകൾ ഇവിടെ കാണാം.',
    'Transparency & Fund Breakdown': 'സുതാര്യത & ഫണ്ട് വിനിയോഗം',
    'Donate Now': 'ഇപ്പോൾ സംഭാവന നൽകുക',

    // Authority Dashboard
    'No active command records': 'സജീവ കമാൻഡ് രേഖകളില്ല',
    'Incidents, shelters, and assignments will appear here.': 'സംഭവങ്ങളും ക്യാമ്പുകളും നിയമനങ്ങളും ഇവിടെ കാണാം.',
    'Open Incidents': 'തുറന്ന സംഭവങ്ങൾ',
    'Shelter Load': 'ക്യാമ്പ് തിരക്ക്',
    'Volunteers': 'വളണ്ടിയർമാർ',
    'Verify & Dispatch Team': 'സ്ഥിരീകരിച്ച് ടീമിനെ അയയ്ക്കുക',
    '+10 Occupants': '+10 ആളുകൾ',
    'Unassigned': 'നിയോഗിച്ചിട്ടില്ല',
    'Reassign': 'മാറ്റുക',
    'Assign Me': 'നിയോഗിക്കുക',
    'HIGH': 'ഉയർന്നത്',
    'MED': 'മിതമായത്',

    // Shelters
    'No shelters loaded': 'ക്യാമ്പുകൾ ലോഡ് ചെയ്തിട്ടില്ല',
    'Refresh to view the relief camp directory.': 'ക്യാമ്പ് പട്ടിക പുതുക്കുക.',
    'No matching relief camps': 'സമാന ദുരിതാശ്വാസ ക്യാമ്പുകളില്ല',
    'Try clearing filters or searching another area in Kollam.': 'ഫിൽട്ടറുകൾ മാറ്റുക അല്ലെങ്കിൽ കൊല്ലത്തെ മറ്റൊരു സ്ഥലം തിരയുക.',
    'Reset Filters': 'ഫിൽട്ടറുകൾ പുനഃസജ്ജമാക്കുക',
    'List': 'പട്ടിക',
    'Clean Water': 'ശുദ്ധജലം',
    'Pets OK': 'വളർത്തുമൃഗങ്ങൾ അനുവദനീയം',
    'Open': 'തുറന്നിരിക്കുന്നു',
    'Full': 'നിറഞ്ഞു',
    'OPEN': 'തുറന്നിരിക്കുന്നു',
    'FILLINGFAST': 'വേഗം നിറയുന്നു',
    'FULL': 'നിറഞ്ഞു',
  };

  static const Map<String, String> _fallbackTerms = {
    'Kollam': 'കൊല്ലം',
    'Kerala': 'കേരളം',
    'Flood': 'പ്രളയം',
    'Risk': 'അപകടസാധ്യത',
    'Low': 'കുറഞ്ഞത്',
    'Medium': 'മിതമായത്',
    'High': 'ഉയർന്നത്',
    'Shelter': 'അഭയകേന്ദ്രം',
    'Shelters': 'അഭയകേന്ദ്രങ്ങൾ',
    'Open': 'തുറന്നിരിക്കുന്നു',
    'Full': 'നിറഞ്ഞു',
    'Filling Fast': 'വേഗം നിറയുന്നു',
    'Offline': 'ഓഫ്‌ലൈൻ',
    'Online': 'ഓൺലൈൻ',
    'Map': 'മാപ്പ്',
    'Alerts': 'മുന്നറിയിപ്പുകൾ',
    'Alert': 'മുന്നറിയിപ്പ്',
    'Verified': 'സ്ഥിരീകരിച്ചത്',
    'Urgent': 'അടിയന്തരം',
    'Active': 'സജീവം',
    'Navigate': 'നാവിഗേറ്റ്',
    'Directions': 'വഴികാട്ടി',
    'Close': 'അടയ്ക്കുക',
    'Cancel': 'റദ്ദാക്കുക',
    'Save': 'സേവ് ചെയ്യുക',
    'Update': 'പുതുക്കുക',
    'Submit': 'സമർപ്പിക്കുക',
    'Back': 'തിരികെ',
    'Help': 'സഹായം',
    'Profile': 'പ്രൊഫൈൽ',
    'Report': 'റിപ്പോർട്ട്',
    'Loading': 'ലോഡ് ചെയ്യുന്നു',
  };
}

class _AppLocalizationsDelegate extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) => ['en', 'ml'].contains(locale.languageCode);

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(AppLocalizations(locale));
  }

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

/// Concise BuildContext helper for zero-boilerplate localization (`context.tr('...')`).
extension ResqLocalizationContext on BuildContext {
  AppLocalizations get loc => AppLocalizations.of(this);
  String tr(String text) => loc.tr(text);
}

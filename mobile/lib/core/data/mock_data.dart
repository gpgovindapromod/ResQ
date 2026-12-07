import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import '../models/app_models.dart';

/// Static Kerala flood response mock dataset (Kollam / Kuttanad / Alappuzha).
class MockData {
  MockData._();

  static const FloodRiskInfo currentRisk = FloodRiskInfo(
    level: RiskLevel.medium,
    areaName: 'Kollam — Ashtamudi Basin',
    tag: 'Elevated',
    description:
        'Kallada river water level is rising steadily after sustained monsoon inflow. Keep emergency kit ready and avoid low-lying ferry roads.',
    updatedAt: 'Updated 8 mins ago',
  );

  static const List<RiskZonePolygon> riskZones = [
    RiskZonePolygon(
      id: 'rz_1',
      name: 'Kallada River Floodplain',
      level: RiskLevel.high,
      advisory: 'Evacuation advisory active for low-lying riverbanks.',
      points: [
        LatLng(8.902, 76.602),
        LatLng(8.906, 76.614),
        LatLng(8.898, 76.619),
        LatLng(8.894, 76.606),
      ],
    ),
    RiskZonePolygon(
      id: 'rz_2',
      name: 'Chinnakada — Pallithottam Belt',
      level: RiskLevel.medium,
      advisory: 'Waterlogging expected during high tide.',
      points: [
        LatLng(8.891, 76.592),
        LatLng(8.895, 76.604),
        LatLng(8.885, 76.606),
        LatLng(8.882, 76.594),
      ],
    ),
    RiskZonePolygon(
      id: 'rz_3',
      name: 'Kadappakada High Ground',
      level: RiskLevel.low,
      advisory: 'Safe staging corridor & primary relief camp zone.',
      points: [
        LatLng(8.899, 76.620),
        LatLng(8.903, 76.630),
        LatLng(8.893, 76.632),
        LatLng(8.890, 76.621),
      ],
    ),
  ];

  static const List<ShelterInfo> shelters = [
    ShelterInfo(
      id: 'sh_1',
      name: 'Govt. Model Boys HSS Camp',
      address: 'Thevally Road, Kollam',
      distanceText: '1.1 km',
      distanceKm: 1.1,
      currentOccupancy: 148,
      maxCapacity: 250,
      location: LatLng(8.8968, 76.6015),
      amenities: ['Food', 'Clean Water', 'Medical', 'Power'],
      hasMedical: true,
      petsAllowed: false,
      verification: VerificationStatus.verified,
      phone: '+91 474 2794002',
      intakeNote: '24/7 intake • North gate open • ID optional during emergency',
      criticalNote: 'Enter via North Gate near Thevally junction. South lane has standing water.',
    ),
    ShelterInfo(
      id: 'sh_2',
      name: 'Kollam Corporation Town Hall',
      address: 'Chinnakada, Kollam',
      distanceText: '1.8 km',
      distanceKm: 1.8,
      currentOccupancy: 340,
      maxCapacity: 400,
      location: LatLng(8.8879, 76.5964),
      amenities: ['Food', 'Clean Water', 'Pets OK', 'Wi-Fi'],
      hasMedical: false,
      petsAllowed: true,
      verification: VerificationStatus.verified,
      phone: '+91 474 2742110',
      intakeNote: '24/7 intake • Ground floor accessible ramp available',
      criticalNote: 'Filling fast. Priority bays reserved for elderly and families with infants.',
    ),
    ShelterInfo(
      id: 'sh_3',
      name: 'St. Aloysius Community Relief Hall',
      address: 'Kadappakada, Kollam',
      distanceText: '2.6 km',
      distanceKm: 2.6,
      currentOccupancy: 180,
      maxCapacity: 180,
      location: LatLng(8.8942, 76.6238),
      amenities: ['Food', 'Medical', 'Power', 'Restrooms'],
      hasMedical: true,
      petsAllowed: true,
      verification: VerificationStatus.verified,
      phone: '+91 474 2765091',
      intakeNote: 'Currently full • Redirecting new arrivals to Town Hall',
      criticalNote: 'At full capacity. Overflow shuttle running every 20 mins to Town Hall.',
    ),
  ];

  static const List<IncidentItem> incidents = [
    IncidentItem(
      id: 'inc_1',
      type: IncidentType.roadBlock,
      title: 'Submerged Approach Road',
      area: 'Munroe Island Ferry Rd',
      description: 'Knee-deep water across 300m stretch; light vehicles blocked.',
      timestamp: '12 mins ago',
      location: LatLng(8.8850, 76.6050),
      verification: VerificationStatus.verified,
      status: 'Dispatched',
      assignedTeam: 'Kerala Police Unit KLM-4',
    ),
    IncidentItem(
      id: 'inc_2',
      type: IncidentType.rescueNeed,
      title: 'Elderly Couple Stranded on 1st Floor',
      area: 'Kallada East Ward 4',
      description: 'Need boat evacuation and insulin replenishment.',
      timestamp: '24 mins ago',
      location: LatLng(8.9012, 76.6122),
      verification: VerificationStatus.verified,
      status: 'Urgent',
      assignedTeam: 'NDRF Boat Bravo-2',
    ),
    IncidentItem(
      id: 'inc_3',
      type: IncidentType.structuralCollapse,
      title: 'Compound Wall Collapse Near Canal',
      area: 'Asramam Link Road',
      description: 'Laterite boundary wall gave way; debris partially blocking lane.',
      timestamp: '48 mins ago',
      location: LatLng(8.8915, 76.6085),
      verification: VerificationStatus.community,
      status: 'Pending Review',
    ),
    IncidentItem(
      id: 'inc_4',
      type: IncidentType.flood,
      title: 'Rapid Overflow at Low Culvert',
      area: 'Paravur Coastal Road',
      description: 'Drainage backflow flooding 12 ground-floor homes.',
      timestamp: '1 hr ago',
      location: LatLng(8.8805, 76.6155),
      verification: VerificationStatus.unverified,
      savedOffline: true,
      status: 'Queued',
    ),
  ];

  static const List<AlertNotice> alerts = [
    AlertNotice(
      id: 'al_1',
      title: 'Orange Alert: Kallada Basin Water Rise',
      description: 'Dam shutter release scheduled by 15 cm at 9:30 PM. Residents near riverbanks move to high ground.',
      area: 'Kollam Sector 4 & Munroe Island',
      timestamp: '10m ago',
      severity: AlertSeverity.high,
      source: 'KSDMA District Control',
      verification: VerificationStatus.verified,
    ),
    AlertNotice(
      id: 'al_2',
      title: 'NH-66 Bypass Traffic Diversion',
      description: 'Main canal bridge closed due to waterlogging. Use Kadappakada elevated route.',
      area: 'Chinnakada — Asramam',
      timestamp: '35m ago',
      severity: AlertSeverity.medium,
      source: 'Kerala Police Traffic',
      verification: VerificationStatus.verified,
    ),
    AlertNotice(
      id: 'al_3',
      title: 'Relief Camp Opened at Govt. HSS',
      description: 'Medical team and hot meals active for 250 evacuees. Drinking water tankers stationed.',
      area: 'Thevally, Kollam',
      timestamp: '1h ago',
      severity: AlertSeverity.low,
      source: 'District Collectorate',
      verification: VerificationStatus.verified,
    ),
    AlertNotice(
      id: 'al_4',
      title: 'Community Report: Power Line Sparking',
      description: 'Reported near East Canal junction. KSEB crew notified; avoid standing water.',
      area: 'East Canal Ward',
      timestamp: '2h ago',
      severity: AlertSeverity.medium,
      source: 'Citizen Report',
      verification: VerificationStatus.community,
    ),
  ];

  static const List<VolunteerTask> volunteerTasks = [
    VolunteerTask(
      id: 'vt_1',
      title: 'Deliver Dry Rations & Drinking Water',
      area: 'Munroe Island Ward 2',
      skillRequired: 'Boat / Logistics',
      urgency: RiskLevel.high,
      eta: '1.4 km away',
    ),
    VolunteerTask(
      id: 'vt_2',
      title: 'First-Aid Triage Support at Town Hall',
      area: 'Chinnakada Relief Camp',
      skillRequired: 'Medical / First Aid',
      urgency: RiskLevel.medium,
      eta: '1.8 km away',
    ),
    VolunteerTask(
      id: 'vt_3',
      title: 'Elderly Evacuation Assistance',
      area: 'Kallada East Ward 4',
      skillRequired: 'Search & Rescue',
      urgency: RiskLevel.high,
      eta: '2.1 km away',
      assignedVolunteer: 'Anandhu K.',
    ),
  ];

  static const List<SafetyGuide> safetyGuides = [
    SafetyGuide(
      id: 'sg_1',
      category: 'Flood Safety',
      title: 'Before & During Flash Floods',
      summary: 'Immediate steps to protect your family and disconnect hazards.',
      steps: [
        'Switch off main electrical breaker and LPG cylinder valve before water enters.',
        'Move vital documents, medicines, and dry rations in waterproof bags.',
        'Never walk or drive through moving floodwater above ankle depth.',
        'Listen to KSDMA 1077 broadcasts and evacuate early when advised.',
      ],
      verifiedBy: 'KSDMA & Kerala Fire Force',
      icon: Icons.flood_rounded,
    ),
    SafetyGuide(
      id: 'sg_2',
      category: 'Health & Hygiene',
      title: 'Preventing Waterborne Illness & Leptospirosis',
      summary: 'Post-flood sanitation and drinking water precautions.',
      steps: [
        'Drink only boiled or chlorinated water; discard exposed food.',
        'Wear boots/gloves when clearing mud; wash limbs with soap and clean water.',
        'Seek Doxycycline prophylaxis from camp medical officers if exposed to floodwater.',
        'Keep wounds covered with waterproof dressing.',
      ],
      verifiedBy: 'Kerala Health Dept.',
      icon: Icons.medical_information_rounded,
    ),
    SafetyGuide(
      id: 'sg_3',
      category: 'Electrical & Snakes',
      title: 'Downed Wires & Wildlife Hazards',
      summary: 'Avoid hidden floodwater dangers after heavy rain.',
      steps: [
        'Stay at least 10m away from fallen electric poles or submerged transformers.',
        'Report snapped lines immediately to KSEB 1912.',
        'Inspect footwear, bedding, and corners with a stick for snakes displaced by water.',
      ],
      verifiedBy: 'KSEB & Forest Rapid Team',
      icon: Icons.electrical_services_rounded,
    ),
  ];

  static const List<DonationCampaign> campaigns = [
    DonationCampaign(
      id: 'dn_1',
      title: 'Kuttanad & Kollam Emergency Ration Kits',
      organizer: 'Kerala Relief Collective (Reg. KLR/2018/441)',
      district: 'Kollam & Alappuzha',
      raisedInr: 485000,
      goalInr: 650000,
      donorsCount: 412,
      verification: VerificationStatus.verified,
      lastAuditDate: '06 Dec 2026',
      auditNote: '100% direct procurement • Daily public ledger & GST receipts published',
      fundBreakdown: [
        '65% Rice, pulses, ORS & baby food packs',
        '25% Clean water tankers & chlorine tablets',
        '10% Last-mile boat fuel & camp logistics',
      ],
    ),
    DonationCampaign(
      id: 'dn_2',
      title: 'Solar Lanterns & Medical Kits for Relief Camps',
      organizer: 'Malabar Doctors Volunteer Network',
      district: 'Pathanamthitta & Wayanad',
      raisedInr: 290000,
      goalInr: 400000,
      donorsCount: 198,
      verification: VerificationStatus.verified,
      lastAuditDate: '05 Dec 2026',
      auditNote: 'Verified by District Disaster Management Authority • Zero admin fee',
      fundBreakdown: [
        '55% Essential medicines & insulin cold packs',
        '30% Rechargeable solar lamps & power banks',
        '15% Hygiene & dignity kits for families',
      ],
    ),
    DonationCampaign(
      id: 'dn_3',
      title: 'Community Boat Fuel Micro-Fund',
      organizer: 'Ashtamudi Fishers Collective',
      district: 'Kollam Coastal Belt',
      raisedInr: 62000,
      goalInr: 120000,
      donorsCount: 54,
      verification: VerificationStatus.community,
      lastAuditDate: '07 Dec 2026 (Self-declared)',
      auditNote: 'Local fishers providing rescue boats; awaiting DDMA audit verification',
      fundBreakdown: [
        '80% Boat diesel & life jackets',
        '20% Waterproof torches & ropes',
      ],
    ),
  ];

  static const List<SosHotline> hotlines = [
    SosHotline(
      title: 'Emergency SOS (Unified)',
      number: '112',
      subtitle: 'Police • Fire • Medical Rapid Response',
      icon: Icons.emergency_rounded,
    ),
    SosHotline(
      title: 'District Disaster Control',
      number: '1077',
      subtitle: 'KSDMA 24/7 • +91 474 2794002',
      icon: Icons.support_agent_rounded,
    ),
    SosHotline(
      title: 'Ambulance & Medical Rescue',
      number: '108',
      subtitle: 'Kaniv 108 Rapid Medical Dispatch',
      icon: Icons.medical_services_rounded,
    ),
    SosHotline(
      title: 'Fire & Rescue Services',
      number: '101',
      subtitle: 'Boat & Structural Rescue Unit',
      icon: Icons.fire_truck_rounded,
    ),
  ];

  /// Road-following mock polylines & turn-by-turn steps across Kollam streets (bypasses Munroe closure).
  static final Map<String, RoadRoute> shelterRoutes = {
    'sh_1': const RoadRoute(
      shelterId: 'sh_1',
      avoidanceNote: 'Via Residency Rd & Thevally Junction (avoids canal waterlogging)',
      polyline: [
        LatLng(8.8932, 76.6141),
        LatLng(8.8936, 76.6114),
        LatLng(8.8944, 76.6088),
        LatLng(8.8952, 76.6062),
        LatLng(8.8956, 76.6039),
        LatLng(8.8963, 76.6024),
        LatLng(8.8968, 76.6015),
      ],
      steps: [
        RouteStep(
          instruction: 'Head west toward High School Jn',
          roadName: 'Asramam – Residency Rd',
          distanceMeters: 310,
          icon: Icons.straight_rounded,
          waypoint: LatLng(8.8936, 76.6114),
        ),
        RouteStep(
          instruction: 'Bear slight right past Collectorate',
          roadName: 'Civil Station Bypass',
          distanceMeters: 420,
          icon: Icons.turn_slight_right_rounded,
          waypoint: LatLng(8.8952, 76.6062),
        ),
        RouteStep(
          instruction: 'Turn right onto Thevally Rd',
          roadName: 'Thevally – Ashtamudi Rd',
          distanceMeters: 380,
          icon: Icons.turn_right_rounded,
          waypoint: LatLng(8.8956, 76.6039),
        ),
        RouteStep(
          instruction: 'Enter North Gate on your left',
          roadName: 'Govt. Model Boys HSS Camp',
          distanceMeters: 160,
          icon: Icons.flag_rounded,
          waypoint: LatLng(8.8968, 76.6015),
        ),
      ],
    ),
    'sh_2': const RoadRoute(
      shelterId: 'sh_2',
      avoidanceNote: 'Via Kadappakada – Chinnakada Elevated Rd (avoids NH bypass block)',
      polyline: [
        LatLng(8.8932, 76.6141),
        LatLng(8.8920, 76.6112),
        LatLng(8.8906, 76.6082),
        LatLng(8.8895, 76.6038),
        LatLng(8.8886, 76.6001),
        LatLng(8.8879, 76.5964),
      ],
      steps: [
        RouteStep(
          instruction: 'Head southwest toward Polayathode',
          roadName: 'Kadappakada Link Rd',
          distanceMeters: 440,
          icon: Icons.turn_slight_left_rounded,
          waypoint: LatLng(8.8920, 76.6112),
        ),
        RouteStep(
          instruction: 'Continue straight through Chinnakada Overbridge',
          roadName: 'Main Trunk Rd (Elevated)',
          distanceMeters: 780,
          icon: Icons.straight_rounded,
          waypoint: LatLng(8.8895, 76.6038),
        ),
        RouteStep(
          instruction: 'Turn left at Clock Tower into Town Hall',
          roadName: 'Kollam Corporation Town Hall',
          distanceMeters: 340,
          icon: Icons.turn_left_rounded,
          waypoint: LatLng(8.8879, 76.5964),
        ),
      ],
    ),
    'sh_3': const RoadRoute(
      shelterId: 'sh_3',
      avoidanceNote: 'Elevated Kadappakada High-Ground Corridor',
      polyline: [
        LatLng(8.8932, 76.6141),
        LatLng(8.8938, 76.6172),
        LatLng(8.8946, 76.6204),
        LatLng(8.8942, 76.6238),
      ],
      steps: [
        RouteStep(
          instruction: 'Head east toward Kadappakada Jn',
          roadName: 'Asramam East Rd',
          distanceMeters: 450,
          icon: Icons.turn_right_rounded,
          waypoint: LatLng(8.8938, 76.6172),
        ),
        RouteStep(
          instruction: 'Continue past Kadappakada High Ground',
          roadName: 'Kollam – Ayoor Rd',
          distanceMeters: 480,
          icon: Icons.straight_rounded,
          waypoint: LatLng(8.8946, 76.6204),
        ),
        RouteStep(
          instruction: 'Arrive at Relief Hall entrance',
          roadName: 'St. Aloysius Community Relief Hall',
          distanceMeters: 220,
          icon: Icons.flag_rounded,
          waypoint: LatLng(8.8942, 76.6238),
        ),
      ],
    ),
  };
}

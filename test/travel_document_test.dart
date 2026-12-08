import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_retali/models/travel_document.dart';

void main() {
  const torikId = '94514df9-ed62-4d38-8f62-39a35dbf212e';
  const sasasId = '563c9a10-54ae-420d-9fa0-e6f4d9d9782a';
  const muthawifId = '34fe12b4-241e-4b02-a9e0-57efcd75aeaf';

  group('TravelDocument recipient filtering', () {
    test('hanya Torik yang bisa melihat dokumen yang di-set ke Torik', () {
      final doc = TravelDocument.fromMap({
        'id': 'bc3f0598-f62d-44a1-b144-f0541794835b',
        'title': 'Dokumen Khusus Torik',
        'visibility': 'public',
        'is_published': true,
        'dokumen_recipient_rules': [
          {
            'id': 'rule-tl',
            'recipient_role': 'tour_leader',
            'recipient_mode': 'selected',
            'dokumen_recipient_users': [
              {'profile_id': torikId},
            ],
          },
          {
            'id': 'rule-mw',
            'recipient_role': 'muthawif',
            'recipient_mode': 'selected',
            'dokumen_recipient_users': [],
          },
        ],
      });

      expect(doc.isVisibleTo(userId: torikId, userRole: 'tour_leader'), isTrue);
      expect(doc.isVisibleTo(userId: sasasId, userRole: 'tour_leader'), isFalse);
      expect(doc.isVisibleTo(userId: muthawifId, userRole: 'muthawif'), isFalse);
      expect(doc.isVisibleTo(userId: null, userRole: 'tour_leader'), isFalse);
    });

    test('mode all mengizinkan semua user pada role tersebut', () {
      final doc = TravelDocument.fromMap({
        'id': 'doc-all-tl',
        'title': 'Dokumen Semua TL',
        'visibility': 'public',
        'is_published': true,
        'dokumen_recipient_rules': [
          {
            'id': 'rule-tl',
            'recipient_role': 'tour_leader',
            'recipient_mode': 'all',
            'dokumen_recipient_users': [],
          },
          {
            'id': 'rule-mw',
            'recipient_role': 'muthawif',
            'recipient_mode': 'selected',
            'dokumen_recipient_users': [],
          },
        ],
      });

      expect(doc.isVisibleTo(userId: torikId, userRole: 'tour_leader'), isTrue);
      expect(doc.isVisibleTo(userId: sasasId, userRole: 'tour_leader'), isTrue);
      expect(doc.isVisibleTo(userId: muthawifId, userRole: 'muthawif'), isFalse);
    });

    test('dokumen tidak published tidak tampil untuk siapa pun', () {
      final doc = TravelDocument.fromMap({
        'id': 'doc-draft',
        'title': 'Draft',
        'visibility': 'public',
        'is_published': false,
        'dokumen_recipient_rules': [
          {
            'id': 'rule-tl',
            'recipient_role': 'tour_leader',
            'recipient_mode': 'all',
            'dokumen_recipient_users': [],
          },
        ],
      });

      expect(doc.isVisibleTo(userId: torikId, userRole: 'tour_leader'), isFalse);
    });

    test('fallback ke visibility jika dokumen lama belum punya rules', () {
      final publicDoc = TravelDocument.fromMap({
        'id': 'doc-legacy-public',
        'title': 'Legacy Public',
        'visibility': 'public',
        'is_published': true,
      });

      expect(
        publicDoc.isVisibleTo(userId: sasasId, userRole: 'tour_leader'),
        isTrue,
      );
      expect(
        publicDoc.isVisibleTo(userId: muthawifId, userRole: 'muthawif'),
        isTrue,
      );
    });
  });
}

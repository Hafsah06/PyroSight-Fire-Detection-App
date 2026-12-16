import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firesafetyapp/utils/formatters/formatter.dart';

/// Model class representing user data.
class UserModel {
  // keep those values which you dont want to upfdate
  final String id;
  String firstName;
  String lastName;
  final String username;
  final String email;
  String phoneNumber;
  String profilePicture;

  /// Constructor for UserModel.
  UserModel({
    required this.id,
    required this.email,
    this.firstName = '',
    this.lastName = '',
    this.phoneNumber = '',
    this.profilePicture = '',
    this.username = '',
  });

  // helper function to get the full name
  String get fullName => '$firstName $lastName';

  // helper function to get the formatted phone number
  String get formattedPhoneNo => TFormatter.formatPhoneNumber(phoneNumber);

  /// Static function to split full name into first and last name.
  static List<String> nameParts(fullName) => fullName.split(" ");

  /// Static function to generate a username from the full name.
  static String generateUsername(fullName) {
    List<String> nameParts = fullName.split(" ");
    String firstName = nameParts[0].toLowerCase();
    String lastName = nameParts.length > 1 ? nameParts[1].toLowerCase() : "";

    String camelCaseUsername =
        "$firstName$lastName"; // Combine first and last name
    String usernameWithPrefix = "cwt_$camelCaseUsername"; // Add "cwt_" prefix
    return usernameWithPrefix;
  }

  /// Static function to create an empty user model.
  static UserModel empty() => UserModel(
    id: '',
    email: '',
    firstName: '',
    lastName: '',
    username: '',
    phoneNumber: '',
    profilePicture: '',
  ); // Default createdAt to current time

  /// Convert model to JSON structure for storing data in Firebase.
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'first': firstName,
      'last': lastName,
      'email': email,
      'phoneNumber': phoneNumber,
      'profilePicture': profilePicture,
      'username': username,
    };
  }

  // Factory method to create UserModel from Firestore document snapshot
  factory UserModel.fromSnapshot(
    DocumentSnapshot<Map<String, dynamic>> document,
  ) {
    if (document.data() != null) {
      final data = document.data()!;
      return UserModel(
        email: data['email'] ?? '',
        id: document.id,
        firstName: data['first'] ?? '',
        lastName: data['last'] ?? '',
        phoneNumber: data['phoneNumber'] ?? '',
        profilePicture: data['profilePicture'] ?? '',
        username: data['username'] ?? '',
      );
    }
    //final data = document.data()!;
    // return UserModel.fromJson(document.id, data);
    return UserModel.empty();
  }

  /* // Static method to create a list of UserModel from QuerySnapshot (for retrieving multiple users)
  static UserModel fromQuerySnapshot(QueryDocumentSnapshot<Object?> doc) {
    final data = doc.data() as Map<String, dynamic>;
    return UserModel.fromJson(doc.id, data);
  }

  /// Factory method to create a UserModel from a Firebase document snapshot.
  factory UserModel.fromJson(String id, Map<String, dynamic> data) {
    return UserModel(
      id: id,
      fullName: data.containsKey('fullName') ? data['fullName'] ?? '' : '',
      email: data.containsKey('email') ? data['email'] ?? '' : '',
      phoneNumber: data.containsKey('phoneNumber')
          ? data['phoneNumber'] ?? ''
          : '',
      profilePicture: data.containsKey('profilePicture')
          ? data['profilePicture'] ?? ''
          : '',
      role: data.containsKey('role')
          ? (data['role'] ?? AppRole.user) == AppRole.admin.name.toString()
                ? AppRole.admin
                : AppRole.user
          : AppRole.user,
      createdAt: data.containsKey('createdAt')
          ? data['createdAt']?.toDate() ?? DateTime.now()
          : DateTime.now(),
      updatedAt: data.containsKey('updatedAt')
          ? data['updatedAt']?.toDate() ?? DateTime.now()
          : DateTime.now(),
      deviceToken: data.containsKey('deviceToken')
          ? data['deviceToken'] ?? ''
          : '',
      isEmailVerified: data.containsKey('isEmailVerified')
          ? data['isEmailVerified'] ?? false
          : false,
      isProfileActive: data.containsKey('isProfileActive')
          ? data['isProfileActive'] ?? false
          : false,
      verificationStatus: data.containsKey('verificationStatus')
          ? _mapVerificationStringToEnum(data['verificationStatus'] ?? '')
          : VerificationStatus.pending,
    );
  }

  // Utility to map a role string to the Roles enum
  static VerificationStatus _mapVerificationStringToEnum(String verification) {
    switch (verification) {
      case 'pending':
        return VerificationStatus.pending;
      case 'approved':
        return VerificationStatus.approved;
      case 'rejected':
        return VerificationStatus.rejected;
      case 'submitted':
        return VerificationStatus.submitted;
      case 'underReview':
        return VerificationStatus.underReview;
      default:
        return VerificationStatus.unknown;
    }
  }*/
}

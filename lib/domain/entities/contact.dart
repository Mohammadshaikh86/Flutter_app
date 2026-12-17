import 'package:equatable/equatable.dart';

/// Per-contact synchronization state in the local source of truth.
enum SyncStatus {
  synced,
  pending,
  failed;

  static SyncStatus fromString(String? value) {
    return SyncStatus.values.firstWhere(
      (e) => e.name == value,
      orElse: () => SyncStatus.synced,
    );
  }
}

/// Sort modes supported by the contacts list.
enum ContactSortOption {
  defaultOrder('Default'),
  nameAsc('Name (A–Z)'),
  cityAsc('City (A–Z)');

  const ContactSortOption(this.label);
  final String label;
}

/// Immutable domain entity representing a contact stored locally and synced
/// with the remote API.
class Contact extends Equatable {
  const Contact({
    required this.localId,
    this.remoteId,
    required this.firstName,
    this.lastName = '',
    required this.email,
    required this.phone,
    this.imageUrl,
    this.username,
    this.companyName,
    this.jobTitle,
    this.city,
    this.addressLine,
    this.country,
    this.syncStatus = SyncStatus.synced,
    this.isDeleted = false,
    this.lastSyncError,
    required this.updatedAt,
  });

  final String localId;
  final int? remoteId;
  final String firstName;
  final String lastName;
  final String email;
  final String phone;
  final String? imageUrl;
  final String? username;
  final String? companyName;
  final String? jobTitle;
  final String? city;
  final String? addressLine;
  final String? country;
  final SyncStatus syncStatus;
  final bool isDeleted;
  final String? lastSyncError;
  final DateTime updatedAt;

  String get fullName {
    final combined = '$firstName $lastName'.trim();
    return combined.isEmpty ? 'Unnamed Contact' : combined;
  }

  String get displayEmail => email.trim().isEmpty ? 'No email' : email.trim();

  String get displayPhone => phone.trim().isEmpty ? 'No phone' : phone.trim();

  String get displayLocation {
    final parts = [
      if (addressLine != null && addressLine!.trim().isNotEmpty)
        addressLine!.trim(),
      if (city != null && city!.trim().isNotEmpty) city!.trim(),
      if (country != null && country!.trim().isNotEmpty) country!.trim(),
    ];
    return parts.join(', ');
  }

  bool get isUnsyncedLocalOnly => remoteId == null;

  Contact copyWith({
    String? localId,
    int? Function()? remoteId,
    String? firstName,
    String? lastName,
    String? email,
    String? phone,
    String? Function()? imageUrl,
    String? Function()? username,
    String? Function()? companyName,
    String? Function()? jobTitle,
    String? Function()? city,
    String? Function()? addressLine,
    String? Function()? country,
    SyncStatus? syncStatus,
    bool? isDeleted,
    String? Function()? lastSyncError,
    DateTime? updatedAt,
  }) {
    return Contact(
      localId: localId ?? this.localId,
      remoteId: remoteId != null ? remoteId() : this.remoteId,
      firstName: firstName ?? this.firstName,
      lastName: lastName ?? this.lastName,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      imageUrl: imageUrl != null ? imageUrl() : this.imageUrl,
      username: username != null ? username() : this.username,
      companyName: companyName != null ? companyName() : this.companyName,
      jobTitle: jobTitle != null ? jobTitle() : this.jobTitle,
      city: city != null ? city() : this.city,
      addressLine: addressLine != null ? addressLine() : this.addressLine,
      country: country != null ? country() : this.country,
      syncStatus: syncStatus ?? this.syncStatus,
      isDeleted: isDeleted ?? this.isDeleted,
      lastSyncError:
          lastSyncError != null ? lastSyncError() : this.lastSyncError,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  List<Object?> get props => [
        localId,
        remoteId,
        firstName,
        lastName,
        email,
        phone,
        imageUrl,
        username,
        companyName,
        jobTitle,
        city,
        addressLine,
        country,
        syncStatus,
        isDeleted,
        lastSyncError,
        updatedAt,
      ];
}

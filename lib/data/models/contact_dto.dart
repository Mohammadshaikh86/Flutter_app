import 'dart:convert';
import 'package:equatable/equatable.dart';
import 'package:contacts_manager/domain/entities/contact.dart';
import 'package:contacts_manager/domain/repositories/contacts_repository.dart';

/// Data transfer object handling DummyJSON serialization and SQLite row mapping.
class ContactDto extends Equatable {
  const ContactDto({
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

  factory ContactDto.fromDummyJson(
    Map<String, dynamic> json, {
    String? localId,
  }) {
    final address = json['address'] as Map<String, dynamic>?;
    final company = json['company'] as Map<String, dynamic>?;
    final rawId = json['id'];
    final remoteId = rawId is int ? rawId : int.tryParse('$rawId');

    return ContactDto(
      localId: localId ?? 'remote_${remoteId ?? DateTime.now().microsecondsSinceEpoch}',
      remoteId: remoteId,
      firstName: _asNonEmptyString(json['firstName']) ?? '',
      lastName: _asNonEmptyString(json['lastName']) ?? '',
      email: _asNonEmptyString(json['email']) ?? '',
      phone: _asNonEmptyString(json['phone']) ?? '',
      imageUrl: _asNonEmptyString(json['image']),
      username: _asNonEmptyString(json['username']),
      companyName: _asNonEmptyString(company?['name']),
      jobTitle: _asNonEmptyString(company?['title']),
      city: _asNonEmptyString(address?['city']),
      addressLine: _asNonEmptyString(address?['address']),
      country: _asNonEmptyString(address?['country']),
      syncStatus: SyncStatus.synced,
      isDeleted: false,
      updatedAt: DateTime.now().toUtc(),
    );
  }

  factory ContactDto.fromDbMap(Map<String, Object?> map) {
    return ContactDto(
      localId: map['local_id']! as String,
      remoteId: map['remote_id'] as int?,
      firstName: (map['first_name'] as String?) ?? '',
      lastName: (map['last_name'] as String?) ?? '',
      email: (map['email'] as String?) ?? '',
      phone: (map['phone'] as String?) ?? '',
      imageUrl: map['image_url'] as String?,
      username: map['username'] as String?,
      companyName: map['company_name'] as String?,
      jobTitle: map['job_title'] as String?,
      city: map['city'] as String?,
      addressLine: map['address_line'] as String?,
      country: map['country'] as String?,
      syncStatus: SyncStatus.fromString(map['sync_status'] as String?),
      isDeleted: ((map['is_deleted'] as int?) ?? 0) == 1,
      lastSyncError: map['last_sync_error'] as String?,
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        (map['updated_at'] as int?) ?? 0,
        isUtc: true,
      ),
    );
  }

  factory ContactDto.fromEntity(Contact entity) {
    return ContactDto(
      localId: entity.localId,
      remoteId: entity.remoteId,
      firstName: entity.firstName,
      lastName: entity.lastName,
      email: entity.email,
      phone: entity.phone,
      imageUrl: entity.imageUrl,
      username: entity.username,
      companyName: entity.companyName,
      jobTitle: entity.jobTitle,
      city: entity.city,
      addressLine: entity.addressLine,
      country: entity.country,
      syncStatus: entity.syncStatus,
      isDeleted: entity.isDeleted,
      lastSyncError: entity.lastSyncError,
      updatedAt: entity.updatedAt,
    );
  }

  Contact toEntity() {
    return Contact(
      localId: localId,
      remoteId: remoteId,
      firstName: firstName,
      lastName: lastName,
      email: email,
      phone: phone,
      imageUrl: imageUrl,
      username: username,
      companyName: companyName,
      jobTitle: jobTitle,
      city: city,
      addressLine: addressLine,
      country: country,
      syncStatus: syncStatus,
      isDeleted: isDeleted,
      lastSyncError: lastSyncError,
      updatedAt: updatedAt,
    );
  }

  Map<String, Object?> toDbMap() {
    return {
      'local_id': localId,
      'remote_id': remoteId,
      'first_name': firstName,
      'last_name': lastName,
      'email': email,
      'phone': phone,
      'image_url': imageUrl,
      'username': username,
      'company_name': companyName,
      'job_title': jobTitle,
      'city': city,
      'address_line': addressLine,
      'country': country,
      'sync_status': syncStatus.name,
      'is_deleted': isDeleted ? 1 : 0,
      'last_sync_error': lastSyncError,
      'updated_at': updatedAt.toUtc().millisecondsSinceEpoch,
    };
  }

  static Map<String, dynamic> draftToDummyJsonPayload(ContactDraft draft) {
    return {
      'firstName': draft.firstName.trim(),
      'lastName': draft.lastName.trim(),
      'email': draft.email.trim(),
      'phone': draft.phone.trim(),
      if (draft.companyName != null || draft.jobTitle != null)
        'company': {
          if (draft.companyName != null && draft.companyName!.trim().isNotEmpty)
            'name': draft.companyName!.trim(),
          if (draft.jobTitle != null && draft.jobTitle!.trim().isNotEmpty)
            'title': draft.jobTitle!.trim(),
        },
      if (draft.city != null || draft.addressLine != null || draft.country != null)
        'address': {
          if (draft.addressLine != null && draft.addressLine!.trim().isNotEmpty)
            'address': draft.addressLine!.trim(),
          if (draft.city != null && draft.city!.trim().isNotEmpty)
            'city': draft.city!.trim(),
          if (draft.country != null && draft.country!.trim().isNotEmpty)
            'country': draft.country!.trim(),
        },
    };
  }

  static String encodeDraftPayload(ContactDraft draft) =>
      jsonEncode(draftToDummyJsonPayload(draft));

  static String? _asNonEmptyString(dynamic value) {
    if (value == null) return null;
    final text = value.toString().trim();
    return text.isEmpty ? null : text;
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

/// Paginated response envelope returned by DummyJSON `/users` endpoints.
class PaginatedUsersResponse extends Equatable {
  const PaginatedUsersResponse({
    required this.users,
    required this.total,
    required this.skip,
    required this.limit,
  });

  final List<ContactDto> users;
  final int total;
  final int skip;
  final int limit;

  bool get hasMore => skip + users.length < total;

  factory PaginatedUsersResponse.fromJson(Map<String, dynamic> json) {
    final rawUsers = (json['users'] as List<dynamic>?) ?? const [];
    return PaginatedUsersResponse(
      users: rawUsers
          .whereType<Map<String, dynamic>>()
          .map((item) => ContactDto.fromDummyJson(item))
          .toList(),
      total: (json['total'] as int?) ?? rawUsers.length,
      skip: (json['skip'] as int?) ?? 0,
      limit: (json['limit'] as int?) ?? rawUsers.length,
    );
  }

  @override
  List<Object?> get props => [users, total, skip, limit];
}

import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:contacts_manager/core/error/app_failure.dart';
import 'package:contacts_manager/data/providers/data_providers.dart';
import 'package:contacts_manager/domain/entities/contact.dart';
import 'package:contacts_manager/domain/repositories/contacts_repository.dart';

final contactDetailStreamProvider =
    StreamProvider.autoDispose.family<Contact?, String>((ref, localId) {
  return ref.watch(watchContactDetailUseCaseProvider).call(localId);
});

class ContactFormState extends Equatable {
  const ContactFormState({
    this.isSubmitting = false,
    this.errorMessage,
  });

  final bool isSubmitting;
  final String? errorMessage;

  ContactFormState copyWith({
    bool? isSubmitting,
    String? Function()? errorMessage,
  }) {
    return ContactFormState(
      isSubmitting: isSubmitting ?? this.isSubmitting,
      errorMessage: errorMessage != null ? errorMessage() : this.errorMessage,
    );
  }

  @override
  List<Object?> get props => [isSubmitting, errorMessage];
}

class ContactFormController extends Notifier<ContactFormState> {
  @override
  ContactFormState build() => const ContactFormState();

  /// Submits create or edit with a synchronous re-entrancy guard against double-taps.
  Future<Contact?> submit({
    String? existingLocalId,
    required ContactDraft draft,
  }) async {
    if (state.isSubmitting) return null;

    state = state.copyWith(isSubmitting: true, errorMessage: () => null);
    try {
      final result = existingLocalId == null
          ? await ref.read(createContactUseCaseProvider).call(draft)
          : await ref
              .read(updateContactUseCaseProvider)
              .call(existingLocalId, draft);
      state = state.copyWith(isSubmitting: false);
      return result;
    } on AppFailure catch (e) {
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: () => e.message,
      );
      return null;
    } catch (e) {
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: () => 'Failed to save contact: $e',
      );
      return null;
    }
  }
}

final contactFormControllerProvider =
    NotifierProvider.autoDispose<ContactFormController, ContactFormState>(
  ContactFormController.new,
);

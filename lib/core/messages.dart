import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'words.dart';

/// What the app says when the backend refuses something. The codes are listed
/// in docs/api.md.
const refusals = {
  'SIGN_IN_REQUIRED': 'Sign in first.',
  'MEMBER_SUSPENDED': 'Your account is suspended, so you cannot do this.',
  'ADMIN_ONLY': 'Only an admin can do this.',
  'EMAIL_NOT_ALLOWED': 'Use your University of Rwanda email. It ends in ur.ac.rw.',
  'TOO_MANY_LISTINGS': 'You already have 20 items on sale. Hide one or wait until one is sold.',
  'PHOTO_COUNT': 'Add 1 to 5 photos.',
  'PHOTO_NOT_YOURS': 'Choose the photo again.',
  'PHOTO_NOT_UPLOADED': 'The photo was not uploaded. Choose it again.',
  'PHOTO_USED_TWICE': 'This photo is already on a listing. Choose another one.',
  'CATEGORY_NOT_AVAILABLE': 'Choose another category.',
  'CAMPUS_NOT_AVAILABLE': 'Choose another campus.',
  'LISTING_NOT_FOUND': 'This listing does not exist or is not yours.',
  'LISTING_LOCKED': 'This listing is reserved, sold or removed, so it cannot be edited.',
  'LISTING_HAS_OFFERS': 'Someone already made an offer, so the title, category and condition are fixed.',
  'LISTING_NOT_ON_SALE': 'This item is no longer on sale.',
  'STATUS_NOT_ALLOWED': 'The status of this listing has changed. Open it again.',
  'OWN_LISTING': 'This is your own listing.',
  'MEMBER_BLOCKED': 'You and this member cannot contact each other.',
  'AMOUNT_NOT_ALLOWED': 'Offer between RWF 100 and RWF 5,000,000.',
  'OFFER_ALREADY_OPEN': 'You already have an open offer here. Withdraw it to make a new one.',
  'OFFER_NOT_OPEN': 'This offer is no longer open.',
  'OFFER_NOT_FOUND': 'This offer does not exist.',
  'SALE_NOT_FOUND': 'This sale does not exist.',
  'SALE_CLOSED': 'This sale has already moved on. Open it again.',
  'SALE_NOT_COMPLETED': 'You can rate once the sale is complete.',
  'SELLER_ONLY': 'Only the seller can do this.',
  'BUYER_ONLY': 'Only the buyer can do this.',
  'REASON_REQUIRED': 'Give a reason of 3 to 300 characters.',
  'RATING_TOO_LATE': 'Ratings close 14 days after the sale.',
  'ALREADY_RATED': 'You already rated this sale.',
  'CONVERSATION_NOT_FOUND': 'This chat does not exist.',
  'MESSAGE_LENGTH': 'Write 1 to 2,000 characters.',
  'REPORT_TARGET': 'You cannot report this.',
  'ALREADY_REPORTED': 'You already reported this. An admin is looking at it.',
  'REPORT_CLOSED': 'Another admin already closed this report.',
  'DECISION_REQUIRED': 'Say if the report is right or not.',
  'MEMBER_NOT_SUSPENDABLE': 'This member is an admin or already suspended.',
  'MEMBER_NOT_SUSPENDED': 'This member is not suspended.',
};

const accountErrors = {
  'invalid_credentials': 'The email or password is wrong.',
  'email_not_confirmed': 'Confirm your email first. Enter the code we sent you.',
  'otp_expired': 'This code is wrong or too old. Check it, or ask for a new one.',
  'weak_password': 'Use at least 8 characters for the password.',
  'same_password': 'Choose a password that is different from the old one.',
  'over_email_send_rate_limit': 'Too many emails were sent. Wait a few minutes and try again.',
  'over_request_rate_limit': 'Too many tries. Wait a few minutes and try again.',
};

/// Turns any error into one sentence that says what to do.
String messageFor(Object error) {
  if (error is ParallelWaitError) {
    // Several requests ran at once: explain the first one that failed.
    final dynamic errors = error.errors;
    final first = errors is List ? errors.nonNulls.first : errors.$1 ?? errors.$2 ?? errors.$3;
    return messageFor((first as AsyncError).error);
  }
  switch (error) {
    case PostgrestException(:final message, :final code):
      return tr(
        refusals[message] ??
            switch (code) {
              '23514' => 'Something in the form is too short, too long or out of range.',
              '42501' => 'You cannot do this.',
              _ => 'Something went wrong. Try again.',
            },
      );
    case AuthRetryableFetchException():
      return tr('No connection. Check your internet and try again.');
    case AuthException(:final message, :final code):
      return tr(refusals[message] ?? accountErrors[code] ?? 'Something went wrong. Try again.');
    case StorageException(:final message):
      if (message.contains('maximum allowed size')) return tr('This photo is too large.');
      if (message.contains('mime type')) return tr('Use a JPG, PNG or WebP photo.');
      return tr('The photo could not be uploaded. Try again.');
    case TimeoutException():
      return tr('No connection. Check your internet and try again.');
    case Refusal(:final message):
      return message;
  }
  // The web and phones name connection errors differently, so look at the text.
  final text = error.toString();
  if (text.contains('ClientException') || text.contains('SocketException')) {
    return tr('No connection. Check your internet and try again.');
  }
  return tr('Something went wrong. Try again.');
}

/// An error whose text is already meant for the person.
class Refusal implements Exception {
  const Refusal(this.message);
  final String message;
}

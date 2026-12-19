//
//  Localized.swift
//  TemplateSwiftUIProject
//
//  Created by Evgenyi on 19.02.25.
//
//        static let homeTest = "tab.home"




import Foundation

enum Localized {

    
    // MARK: - Onboarding
    enum Onboarding {
        static let backButton = "onboarding.back_button"
        static let nextButton = "onboarding.next_button"
        static let getStartedButton = "onboarding.get_started_button"
        static let welcomeTitle = "onboarding.page_welcome.title"
        static let welcomeDescription = "onboarding.page_welcome.description"
        static let discoverTitle = "onboarding.page_discover.title"
        static let discoverDescription = "onboarding.page_discover.description"
        static let getStartedTitle = "onboarding.page_get_started.title"
        static let getStartedDescription = "onboarding.page_get_started.description"
    }
    
    // MARK: - NetworkStatusBanner
    enum NetworkStatusBanner {
        static let noInternetConnection = "network_status_banner.no_internet_connection"
    }

    
    // MARK: - Tab Bar
    
    enum TabBar {
        static let home = "tab.home"
        static let library = "tab.library"
        static let profile = "tab.profile"
    }

    
    
    // MARK: - Droplist View Navigation Stack
    enum Droplist {
        static let title = "droplist.title"
        static let loading = "droplist.loading"
        
        enum CompositView {
            static let allTracks = "droplist.compositView.allTracks"
            static let dropTop = "droplist.compositView.dropTop"
            static let retry = "droplist.compositView.retry"
            static let failedToLoadData = "droplist.compositView.failedToLoadData"
        }
        
        enum ContentErrorView {
            static let title = "droplist.contentErrorView.title"
            static let description = "droplist.contentErrorView.description"
            static let refreshButton = "droplist.contentErrorView.refresh_button"
        }
    }

    enum DropTopContentView {

        static let title =
            "dropTopContentView.title"

        static let paginationError =
            "dropTopContentView.paginationError"

        static let retry =
            "dropTopContentView.retry"

        enum Tag {

            static let all =
                "dropTopContentView.tag.all"

            static let topYear =
                "dropTopContentView.tag.topYear"

            static let topQuarter =
                "dropTopContentView.tag.topQuarter"

            static let artist =
                "dropTopContentView.tag.artist"
        }
    }

    enum TracklistView {
        static let loading = "tracklistView.loading"
        static let failedToLoadData = "tracklistView.failedToLoadData"
        static let retry = "tracklistView.retry"

        enum Toast {
            static let addedToPlaylist = "tracklistView.toast.addedToPlaylist"
            static let trackAlreadyAdded = "tracklistView.toast.trackAlreadyAdded"
            static let failedToAddTrack = "tracklistView.toast.failedToAddTrack"
        }

        enum Menu {
            static let addToPlaylist = "tracklistView.menu.addToPlaylist"
            static let openInYouTubeMusic = "tracklistView.menu.openInYouTubeMusic"
        }
    }
    
    
    // MARK: - Profile Navigation Stack
    
        // MARK: - Profile View
        enum Profile {
            static let title = "profile.title"
            
            enum ToggleCellView {
                static let notification = "profile.toggleCellView.notification"
                static let darkMode = "profile.toggleCellView.dark_mode"
            }
            
            enum NavigationCellView {
                static let changeLanguage = "profile.navigationCellView.change_language"
                static let aboutUs = "profile.navigationCellView.about_us"
                static let createAccount = "profile.navigationCellView.create_account"
            }
            
            enum DeleteAccountCellView {
                static let deleteAccount = "profile.deleteAccountCellView.delete_account"
                static let confirmationTitle = "profile.deleteAccountCellView.confirmation_title"
                static let confirmationMessage = "profile.deleteAccountCellView.confirmation_message"
                static let confirmationDeleteButton = "profile.deleteAccountCellView.confirmation_delete_button"
                static let confirmationCancelButton = "profile.deleteAccountCellView.confirmation_cancel_button"
            }
            
            enum UserInfoCellView {
                static let guest = "profile.userInfoCellView.guest"
                static let noName = "profile.userInfoCellView.no_name"
                static let anonymousMode = "profile.userInfoCellView.anonymous_mode"
                static let error = "profile.userInfoCellView.error"
                static let loading = "profile.userInfoCellView.loading"
                static let noLastName = "profile.userInfoCellView.no_last_name"
            }
        }
    
    // ChangeLanguageView
    enum ChangeLanguageView {
        static let title = "profile.changeLanguageView.title"
    }
    
    // UserInfoEditView
    enum UserInfoEditView {
        static let title = "profile.userInfoEditView.title"
        static let editPhoto = "profile.userInfoEditView.edit_photo"
        static let name = "profile.userInfoEditView.name"
        static let lastName = "profile.userInfoEditView.last_name"
        static let done = "profile.userInfoEditView.done"
        static let dialogEditPhoto = "profile.userInfoEditView.dialog_edit_photo"
        static let chooseFromLibrary = "profile.userInfoEditView.choose_from_library"
        static let takePhoto = "profile.userInfoEditView.take_photo"
        static let deletePhoto = "profile.userInfoEditView.delete_photo"
        static let cameraPlaceholder = "profile.userInfoEditView.camera_placeholder"
    }

    
    // MARK: - Auth View -
    
    
    // SignUpView
    enum SignUpView {
        static let email = "signup.email"
        static let emailPlaceholder = "signup.email_placeholder"
        static let password = "signup.password"
        static let passwordPlaceholder = "signup.password_placeholder"
        static let register = "signup.register"
        static let or = "signup.or"
        static let alreadyHaveAccount = "signup.already_have_account"
        static let signIn = "signup.sign_in"
        static let navigationTitle = "signup.navigation_title"
    }
    
    
    // SignInView
    enum SignInView {
        static let title = "profile.signInView.title"
        static let email = "profile.signInView.email"
        static let emailPlaceholder = "profile.signInView.email_placeholder"
        static let password = "profile.signInView.password"
        static let passwordPlaceholder = "profile.signInView.password_placeholder"
        static let forgotPassword = "profile.signInView.forgot_password"
        static let login = "profile.signInView.login"
        static let or = "profile.signInView.or"
        static let noAccount = "profile.signInView.no_account"
        static let signUp = "profile.signInView.sign_up"
        static let anonymousWarningTitle = "profile.signInView.anonymous_warning_title"
        static let anonymousWarningMessage = "profile.signInView.anonymous_warning_message"
        static let anonymousWarningContinue = "profile.signInView.anonymous_warning_continue"
        static let anonymousWarningCancel = "profile.signInView.anonymous_warning_cancel"
    }

    
    // ReauthenticateView
    enum ReauthenticateView {
        static let title = "profile.reauthenticateView.title"
        static let forgotPassword = "profile.reauthenticateView.forgot_password"
        static let confirm = "profile.reauthenticateView.confirm"
        static let reauthGoogle = "profile.reauthenticateView.reauth_google"
        static let reauthApple = "profile.reauthenticateView.reauth_apple"
        
        static let email = "profile.reauthenticateView.email"
        static let emailPlaceholder = "profile.reauthenticateView.email_placeholder"
        static let password = "profile.reauthenticateView.password"
        static let passwordPlaceholder = "profile.reauthenticateView.password_placeholder"
        static let or = "profile.reauthenticateView.or"
    }
    
    
    // ForgotPasswordView
    enum ForgotPasswordView {
        static let title = "profile.forgotPasswordView.title"
        static let email = "profile.forgotPasswordView.email"
        static let emailPlaceholder = "profile.forgotPasswordView.email_placeholder"
        static let sendResetLink = "profile.forgotPasswordView.send_reset_link"
    }

    enum ForgotPasswordViewModel {
        static let emptyEmailError = "profile.forgotPasswordViewModel.empty_email_error"
        static let invalidEmailError = "profile.forgotPasswordViewModel.invalid_email_error"
    }



    // MARK: - Gallery Navigation Stack
    // (Добавьте локализованные строки для Gallery, если они будут)
    
    // Gallery view
    enum Gallery {
        static let title = "gallery.title"
        static let loading = "gallery.loading"
        
        enum ContentErrorView {
            static let title = "gallery.contentErrorView.title"
            static let description = "gallery.contentErrorView.description"
            static let refreshButton = "gallery.contentErrorView.refresh_button"
        }
        
        // Новые ключи для GalleryCompositView
        enum GalleryCompositView {
            static let mallHeader = "gallery.galleryCompositView.mallHeader"
            static let shopHeader = "gallery.galleryCompositView.shopHeader"
            static let productHeader = "gallery.galleryCompositView.productHeader"
        }
    }
    
    
    
    
    
    
    
    // MARK: - Alerts -
    
    
    // Alerts Global
    enum AlertViewGlobal {
        static let tryAgain = "global.alertView.try_again"
        static let ok = "global.alertView.ok"
    }

    
    
    
    
    
    // MARK: - Firebase Errors -
    
    
    // MARK: - Title Alert
    
    enum TitleOfFailedOperationFirebase {
        static let addingOrChangingBook = "error.adding_or_changing_book"
        static let deletingBook = "error.deleting_book"
        static let authentication = "error.authentication"
        static let database = "error.database"
        static let signUp = "error.sign_up"
        static let signIn = "error.sign_in"
        static let forgotPassword = "error.forgot_password"
        static let accountDeletion = "error.account_deletion"
        static let editingProfileFields = "error.editing_profile_fields"
        static let fetchingProfileData = "error.fetching_profile_data"
        static let deletingProfileAvatar = "error.deleting_profile_avatar"
        static let reauthenticate = "error.reauthenticate"
        static let forgotPasswordOperation = "error.forgot_password_operation"

    }
    
    enum TitleOfSuccessOperationFirebase {
        static let signUp = "title.success.sign_up"
        static let signIn = "title.success.sign_in"
        static let accountDeletion = "title.success.account_deletion"
        static let reauthenticate = "title.success.reauthenticate"
        static let forgotPassword = "title.success.forgot_password"
    }
    
    enum TitleOfFailedOperationPickingImage {
        static let pickingImage = "error.picking_image"
    }

    // MARK: - Message Alert

    enum MessageOfSuccessOperationFirebase {
        static let signUp = "message.success.sign_up"
        static let signIn = "message.success.sign_in"
        static let accountDeletion = "message.success.account_deletion"
        static let reauthenticate = "message.success.reauthenticate"
        static let forgotPassword = "message.success.forgot_password"
    }
    
    
    
    
    
    
    
    
    
    // MARK: - Custom Firebase Error -

    enum AppInternalError {
        static var defaultError = "error.custom_firebase.default_error"
        static var invalidCollectionPath = "error.custom_firebase.invalid_collection_path"
        static var failedDeployOptionalError = "error.custom_firebase.failed_deploy_optional_error"
        static var failedDeployOptionalID = "error.custom_firebase.failed_deploy_optional_id"
        static var jsonConversionFailed = "error.custom_firebase.json_conversion_failed"
        static var notSignedIn = "error.custom_firebase.not_signed_in"
        static var anonymousAuthError = "error.anonymous_auth"
        static var emptyResult = "error.custom_firebase.empty_result"
        static var snapshotIsEmpty = "error.custom_firebase.snapshot_is_empty"
        static var docsIsEmpty = "error.custom_firebase.docs_is_empty"
        static var nilSnapshot = "error.custom_firebase.nil_snapshot"
        static var imageEncodingFailed = "error.custom_firebase.image_encoding_failed"
        static var delayedConfirmation = "error.custom_firebase.delayed_confirmation"
        static var staleUserSession = "error.custom_firebase.stale_user_session"
        static var entityDeallocated = "error.custom_firebase.entity_deallocated"
        static var invalidJSONStructure = "error.custom_firebase.invalid_json_structure"
        static var profileLoadAnonymousUser = "error.custom_firebase.profile_load_anonymous_user"
        static var profileLoadMissingUID = "error.custom_firebase.profile_load_missing_uid"
        static var missingAuthProvidersForPermanentUser = "error.custom_firebase.missing_auth_providers_for_permanent_user"
        static var missingPrimaryProviderForPermanentUser = "error.custom_firebase.missing_primary_provider_for_permanent_user"
        static var storageReturnedNilURL = "error.custom_firebase.storage_returned_nil_url"
        static var firebaseReturnedNilResult = "error.custom_firebase.firebase_returned_nil_result"

        // ошибки Google SDK
        static var googleMissingClientID = "error.custom_firebase.google_missing_client_id"
        static var googleMissingPresentingVC = "error.custom_firebase.google_missing_presenting_vc"
        static var googleMissingTokens = "error.custom_firebase.google_missing_tokens"
        static var cacheInvalidated = "error.custom_firebase.cache_invalidated"
    }
    
    enum FirebaseInternalError {
        static var defaultError = "error.custom_firebase.default_error"
        static var invalidCollectionPath = "error.custom_firebase.invalid_collection_path"
        static var failedDeployOptionalError = "error.custom_firebase.failed_deploy_optional_error"
        static var failedDeployOptionalID = "error.custom_firebase.failed_deploy_optional_id"
        static var jsonConversionFailed = "error.custom_firebase.json_conversion_failed"
        static var notSignedIn = "error.custom_firebase.not_signed_in"
        static var anonymousAuthError = "error.anonymous_auth"
        static var emptyResult = "error.custom_firebase.empty_result"
        static var nilSnapshot = "error.custom_firebase.nil_snapshot"
        static var imageEncodingFailed = "error.custom_firebase.image_encoding_failed"
        static var delayedConfirmation = "error.custom_firebase.delayed_confirmation"
        static var staleUserSession = "error.custom_firebase.stale_user_session"
    }
    
    // MARK: - Auth Errors
    enum Auth {
        static let providerAlreadyLinked = "error.auth.provider_already_linked"
        static let credentialAlreadyInUse = "error.auth.credential_already_in_use"
        static let tooManyRequests = "error.auth.too_many_requests"
        static let userTokenExpired = "error.auth.user_token_expired"
        static let invalidUserToken = "error.auth.invalid_user_token"
        static let userMismatch = "error.auth.user_mismatch"
        static let requiresRecentLogin = "error.auth.requires_recent_login"
        static let emailAlreadyInUse = "error.auth.email_already_in_use"
        static let invalidEmail = "error.auth.invalid_email"
        static let weakPassword = "error.auth.weak_password"
        static let networkError = "error.auth.network_error"
        static let keychainError = "error.auth.keychain_error"
        static let userNotFound = "error.auth.user_not_found"
        static let wrongPassword = "error.auth.wrong_password"
        static let expiredActionCode = "error.auth.expired_action_code"
        static let invalidCredential = "error.auth.invalid_credential"
        static let invalidRecipientEmail = "error.auth.invalid_recipient_email"
        static let missingEmail = "error.auth.missing_email"
        static let userDisabled = "error.auth.user_disabled"
        static let invalidSender = "error.auth.invalid_sender"
        static let accountExistsWithDifferentCredential = "error.auth.account_exists_with_different_credential"
        static let operationNotAllowed = "error.auth.operation_not_allowed"
        static let generic = "error.auth.generic"
    }
    
    // MARK: - Firestore Errors
    enum Firestore {
        static let cancelled = "error.firestore.cancelled"
        static let unavailable = "error.firestore.unavailable"
        static let invalidArgument = "error.firestore.invalid_argument"
        static let unknown = "error.firestore.unknown"
        static let deadlineExceeded = "error.firestore.deadline_exceeded"
        static let notFound = "error.firestore.not_found"
        static let alreadyExists = "error.firestore.already_exists"
        static let permissionDenied = "error.firestore.permission_denied"
        static let resourceExhausted = "error.firestore.resource_exhausted"
        static let failedPrecondition = "error.firestore.failed_precondition"
        static let aborted = "error.firestore.aborted"
        static let outOfRange = "error.firestore.out_of_range"
        static let unimplemented = "error.firestore.unimplemented"
        static let internalError = "error.firestore.internal"
        static let dataLoss = "error.firestore.data_loss"
        static let unauthenticated = "error.firestore.unauthenticated"
        static let generic = "error.firestore.generic"
    }
    
    // MARK: - Storage Errors
    enum Storage {
        static let objectNotFound = "error.storage.object_not_found"
        static let bucketNotFound = "error.storage.bucket_not_found"
        static let projectNotFound = "error.storage.project_not_found"
        static let quotaExceeded = "error.storage.quota_exceeded"
        static let unauthenticated = "error.storage.unauthenticated"
        static let unauthorized = "error.storage.unauthorized"
        static let retryLimitExceeded = "error.storage.retry_limit_exceeded"
        static let nonMatchingChecksum = "error.storage.non_matching_checksum"
        static let downloadSizeExceeded = "error.storage.download_size_exceeded"
        static let cancelled = "error.storage.cancelled"
        static let invalidArgument = "error.storage.invalid_argument"
        static let unknown = "error.storage.unknown"
        static let bucketMismatch = "error.storage.bucket_mismatch"
        static let internalError = "error.storage.internal_error"
        static let pathError = "error.storage.path_error"
        static let generic = "error.storage.generic"
    }
    
    // MARK: - Realtime Database Errors
    enum RealtimeDatabase {
        static let networkError = "error.realtime_database.network_error"
        static let timeout = "error.realtime_database.timeout"
        static let operationCancelled = "error.realtime_database.operation_cancelled"
        static let hostNotFound = "error.realtime_database.host_not_found"
        static let cannotConnectToHost = "error.realtime_database.cannot_connect_to_host"
        static let networkConnectionLost = "error.realtime_database.network_connection_lost"
        static let resourceUnavailable = "error.realtime_database.resource_unavailable"
        static let authenticationCancelled = "error.realtime_database.authentication_cancelled"
        static let authenticationRequired = "error.realtime_database.authentication_required"
        static let generic = "error.realtime_database.generic"
    }
    
    // MARK: - Google SignIn Errors
    
    enum GoogleSignInError {
        // 📌 Основные ошибки (строго по документации iOS SDK)
        static var defaultError        = "error.google_signin.default_error"          // -1 → unknown
        static var keychainError       = "error.google_signin.keychain_error"         // -2 → keychain
        static var noHandlers          = "error.google_signin.no_handlers"            // -3 → noCurrentUser
        static var noAuthInKeychain    = "error.google_signin.no_auth_in_keychain"    // -4 → hasNoAuthInKeychain
        static var cancelled           = "error.google_signin.cancelled"              // -5 → canceled
        static var emmError            = "error.google_signin.emm_error"              // -6 → emmError
        static var scopesAlreadyGranted = "error.google_signin.scopes_already_granted"// -7 → scopesAlreadyGranted
        static var userMismatch        = "error.google_signin.user_mismatch"          // -8 → mismatchWithCurrentUser

        // 📌 Возможные/кастомные ошибки (оставляем для совместимости)
        static var noValidTokens       = "error.google_signin.no_valid_tokens"
        static var invalidClientID     = "error.google_signin.invalid_client_id"
        static var networkError        = "error.google_signin.network_error"
        static var serverError         = "error.google_signin.server_error"
        static var tokenExchangeFailed = "error.google_signin.token_exchange_failed"
        static var scopeError          = "error.google_signin.scope_error"
    }

        
        // MARK: - PhotoPickerError
        enum PhotoPickerError {
            static let noItemAvailable = "error.photo_picker.no_item_available"
            static let itemUnavailable = "error.photo_picker.item_unavailable"
            static let unsupportedType = "error.photo_picker.unsupported_type"
            static let iCloudRequired  = "error.photo_picker.icloud_required"
            static let loadFailed = "error.photo_picker.load_failed"
            static let unknown = "error.photo_picker.unknown"
            static let generalFailure = "error.photo_picker.general_failure"
        }
    
    
    // MARK: - Validation string
    enum ValidSignUp {
        static let emailEmpty = "signup.email_empty"
        static let emailInvalid = "signup.email_invalid"
        static let passwordEmpty = "signup.password_empty"
        static let passwordTooShort = "signup.password_too_short"
        static let passwordNoDigit = "signup.password_no_digit"
        static let passwordNoLowercase = "signup.password_no_lowercase"
        static let passwordNoUppercase = "signup.password_no_uppercase"
    }
    
    
    
    
    
    
    
    
    
    
    
    
    // MARK: - legacy Home View Navigation Stack
    
    
    // Home view
    enum Home {
        static let title = "home.title"
        static let addButton = "home.add_button"
        static let loading = "home.loading"
        
        enum BookRowView {
            static let swipeActionsDelete = "home.bookRowView.swipeActions_delete"
        }
        
        enum ContentErrorView {
            static let title = "home.contentErrorView.title"
            static let description = "home.contentErrorView.description"
            static let refreshButton = "home.contentErrorView.refresh_button"
        }
        
        enum EmptyStateView {
            static let title = "empty_state_view.title"
        }
    }
    
    // BookDetailsView
    enum BookDetailsView {
        static let title = "book_details.title"
        static let description = "book_details.description"
        static let author = "book_details.author"
        static let goToSomeViewButton = "book_details.go_to_some_view_button"
        static let navigationTitle = "book_details.navigation_title"
        static let editButton = "book_details.edit_button"
    }
    
    // BookEditView
    enum BookEditView {
        static let cancel = "book_edit.cancel"
        static let done = "book_edit.done"
        static let save = "book_edit.save"
        static let newBook = "book_edit.new_book"
        static let bookSection = "book_edit.book_section"
        static let title = "book_edit.title"
        static let description = "book_edit.description"
        static let pathImage = "book_edit.path_image"
        static let authorSection = "book_edit.author_section"
        static let author = "book_edit.author"
        static let deleteBook = "book_edit.delete_book"
        static let confirmationDialog = "book_edit.confirmation_dialog"
    }
    
}








//    enum DropTopContentView {
//        static let title =
//            "dropTopContentView.title"
//
//        static let paginationError =
//            "dropTopContentView.paginationError"
//
//        static let loadMore =
//            "dropTopContentView.loadMore"
//
//        enum Tag {
//            static let all =
//                "dropTopContentView.tag.all"
//
//            static let topYear =
//                "dropTopContentView.tag.topYear"
//
//            static let topQuarter =
//                "dropTopContentView.tag.topQuarter"
//
//            static let artist =
//                "dropTopContentView.tag.artist"
//        }
//    }

//    enum TabBar {
//        static let home = "tab.home"
//        static let gallery = "tab.gallery"
//        static let profile = "tab.profile"
//    }



//
//enum Localized {
//    
//    
//    // MARK: - Onboarding
//    enum Onboarding {
//        static let backButton = localized("onboarding.back_button")
//        static let nextButton = localized("onboarding.next_button")
//        static let getStartedButton = localized("onboarding.get_started_button")
//        static let welcomeTitle = localized("onboarding.page_welcome.title")
//        static let welcomeDescription = localized("onboarding.page_welcome.description")
//        static let discoverTitle = localized("onboarding.page_discover.title")
//        static let discoverDescription = localized("onboarding.page_discover.description")
//        static let getStartedTitle = localized("onboarding.page_get_started.title")
//        static let getStartedDescription = localized("onboarding.page_get_started.description")
//    }
//    
//    // MARK: - Tab Bar
//    enum TabBar {
//        static let home = localized("tab.home")
//        static let gallery = localized("tab.gallery")
//        static let profile = localized("tab.profile")
//    }
//    
//    // MARK: - Home View Navigation Stack
//    
//    //Home view
//    enum Home {
//        static let title = localized("home.title")
//        static let addButton = localized("home.add_button")
//        static let loading = localized("home.loading")
//        enum BookRowView {
//            static let swipeActionsDelete = localized("home.bookRowView.swipeActions_delete")
//        }
//        enum ContentErrorView {
//            static let title = localized("home.contentErrorView.title")
//            static let description = localized("home.contentErrorView.description")
//            static let refreshButton = localized("home.contentErrorView.refresh_button")
//        }
//    }
//    
//    //BookDetailsView
//    enum BookDetailsView {
//            static let title = localized("book_details.title")
//            static let description = localized("book_details.description")
//            static let author = localized("book_details.author")
//            static let goToSomeViewButton = localized("book_details.go_to_some_view_button")
//            static let navigationTitle = localized("book_details.navigation_title")
//            static let editButton = localized("book_details.edit_button")
//        }
//    
//    //BookEditView
//    enum BookEditView {
//        static let cancel = localized("book_edit.cancel")
//        static let done = localized("book_edit.done")
//        static let save = localized("book_edit.save")
//        static let newBook = localized("book_edit.new_book")
//        static let bookSection = localized("book_edit.book_section")
//        static let title = localized("book_edit.title")
//        static let description = localized("book_edit.description")
//        static let pathImage = localized("book_edit.path_image")
//        static let authorSection = localized("book_edit.author_section")
//        static let author = localized("book_edit.author")
//        static let deleteBook = localized("book_edit.delete_book")
//        static let confirmationDialog = localized("book_edit.confirmation_dialog")
//    }
//    
//    // MARK: - Profile Navigation Stack
//    // (Добавьте локализованные строки для Profile, если они будут)
//    
//    // MARK: - Gallery Navigation Stack
//    // (Добавьте локализованные строки для Gallery, если они будут)
//    
//    // MARK: - Alerts - Global
//    enum Alerts {
//        static let title = localized("alert.title")
//        static let defaultMessage = localized("alert.default_message")
//    }
//    
//    
//    // MARK: - Firebase Errors -
//    
//    enum DescriptionOfOperationError {
//        static let addingOrChangingBook = localized("error.adding_or_changing_book")
//        static let deletingBook = localized("error.deleting_book")
//        static let authentication = localized("error.authentication")
//        static let database = localized("error.database")
//    }
//    
//    // MARK: - Custom Firebase Error -
//    
//    enum FirebaseEnternalError {
//        static var defaultError = localized("error.custom_firebase.default_error")
//        static var invalidCollectionPath = localized("error.custom_firebase.invalid_collection_path")
//        static var failedDeployOptionalError = localized("error.custom_firebase.failed_deploy_optional_error")
//        static var failedDeployOptionalID = localized("error.custom_firebase.failed_deploy_optional_id")
//        static var jsonConversionFailed = localized("error.custom_firebase.json_conversion_failed")
//        static var notSignedIn = localized("error.custom_firebase.not_signed_in")
//        static var anonymousAuthError = localized("error.anonymous_auth")
//    }
//    
//    // MARK: - Auth Errors
//    enum Auth {
//        static let providerAlreadyLinked = localized("error.auth.provider_already_linked")
//        static let credentialAlreadyInUse = localized("error.auth.credential_already_in_use")
//        static let tooManyRequests = localized("error.auth.too_many_requests")
//        static let userTokenExpired = localized("error.auth.user_token_expired")
//        static let invalidUserToken = localized("error.auth.invalid_user_token")
//        static let userMismatch = localized("error.auth.user_mismatch")
//        static let requiresRecentLogin = localized("error.auth.requires_recent_login")
//        static let emailAlreadyInUse = localized("error.auth.email_already_in_use")
//        static let invalidEmail = localized("error.auth.invalid_email")
//        static let weakPassword = localized("error.auth.weak_password")
//        static let networkError = localized("error.auth.network_error")
//        static let keychainError = localized("error.auth.keychain_error")
//        static let userNotFound = localized("error.auth.user_not_found")
//        static let wrongPassword = localized("error.auth.wrong_password")
//        static let expiredActionCode = localized("error.auth.expired_action_code")
//        static let invalidCredential = localized("error.auth.invalid_credential")
//        static let invalidRecipientEmail = localized("error.auth.invalid_recipient_email")
//        static let missingEmail = localized("error.auth.missing_email")
//        static let userDisabled = localized("error.auth.user_disabled")
//        static let invalidSender = localized("error.auth.invalid_sender")
//        static let accountExistsWithDifferentCredential = localized("error.auth.account_exists_with_different_credential")
//        static let operationNotAllowed = localized("error.auth.operation_not_allowed")
//        static let generic = localized("error.auth.generic")
//    }
//    
//    // MARK: - Firestore Errors
//    enum Firestore {
//        static let cancelled = localized("error.firestore.cancelled")
//        static let unavailable = localized("error.firestore.unavailable")
//        static let invalidArgument = localized("error.firestore.invalid_argument")
//        static let unknown = localized("error.firestore.unknown")
//        static let deadlineExceeded = localized("error.firestore.deadline_exceeded")
//        static let notFound = localized("error.firestore.not_found")
//        static let alreadyExists = localized("error.firestore.already_exists")
//        static let permissionDenied = localized("error.firestore.permission_denied")
//        static let resourceExhausted = localized("error.firestore.resource_exhausted")
//        static let failedPrecondition = localized("error.firestore.failed_precondition")
//        static let aborted = localized("error.firestore.aborted")
//        static let outOfRange = localized("error.firestore.out_of_range")
//        static let unimplemented = localized("error.firestore.unimplemented")
//        static let internalError = localized("error.firestore.internal")
//        static let dataLoss = localized("error.firestore.data_loss")
//        static let unauthenticated = localized("error.firestore.unauthenticated")
//        static let generic = localized("error.firestore.generic")
//    }
//    
//    // MARK: - Storage Errors
//    enum Storage {
//        static let objectNotFound = localized("error.storage.object_not_found")
//        static let bucketNotFound = localized("error.storage.bucket_not_found")
//        static let projectNotFound = localized("error.storage.project_not_found")
//        static let quotaExceeded = localized("error.storage.quota_exceeded")
//        static let unauthenticated = localized("error.storage.unauthenticated")
//        static let unauthorized = localized("error.storage.unauthorized")
//        static let retryLimitExceeded = localized("error.storage.retry_limit_exceeded")
//        static let nonMatchingChecksum = localized("error.storage.non_matching_checksum")
//        static let downloadSizeExceeded = localized("error.storage.download_size_exceeded")
//        static let cancelled = localized("error.storage.cancelled")
//        static let invalidArgument = localized("error.storage.invalid_argument")
//        static let unknown = localized("error.storage.unknown")
//        static let bucketMismatch = localized("error.storage.bucket_mismatch")
//        static let internalError = localized("error.storage.internal_error")
//        static let pathError = localized("error.storage.path_error")
//        static let generic = localized("error.storage.generic")
//    }
//    
//    // MARK: - Realtime Database Errors
//    enum RealtimeDatabase {
//        static let networkError = localized("error.realtime_database.network_error")
//        static let timeout = localized("error.realtime_database.timeout")
//        static let operationCancelled = localized("error.realtime_database.operation_cancelled")
//        static let hostNotFound = localized("error.realtime_database.host_not_found")
//        static let cannotConnectToHost = localized("error.realtime_database.cannot_connect_to_host")
//        static let networkConnectionLost = localized("error.realtime_database.network_connection_lost")
//        static let resourceUnavailable = localized("error.realtime_database.resource_unavailable")
//        static let authenticationCancelled = localized("error.realtime_database.authentication_cancelled")
//        static let authenticationRequired = localized("error.realtime_database.authentication_required")
//        static let generic = localized("error.realtime_database.generic")
//    }
//    
//    private static func localized(_ key: String) -> String {
//        return NSLocalizedString(key, comment: "")
//    }
//}

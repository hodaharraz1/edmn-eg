package eg.edmn.azmn.admin

/**
 * MONITOR-CODES-01: the server codes the console used to print raw.
 *
 * The audit trail sends `deal.created` and `auth.login_failed`, a dispute sends `NOT_RECEIVED`, a shipment sends
 * `bosta`. Staff read Arabic, so every code the server can send maps to a sentence the app already ships; a code this
 * build does not know becomes [R.string.admin_code_unknown] instead of the token, so no screen shows an English
 * internal next to Arabic copy.
 */
fun adminActionLabel(code: String): Int = when (code) {
    "account.closed" -> R.string.admin_action_account_closed
    "account.closure_blocked" -> R.string.admin_action_account_closure_blocked
    "account.closure_execution_requested" -> R.string.admin_action_account_closure_execution_requested
    "account.closure_withdrawn" -> R.string.admin_action_account_closure_withdrawn
    "account.profile_updated" -> R.string.admin_action_account_profile_updated
    "auth.login_delayed" -> R.string.admin_action_auth_login_delayed
    "auth.login_failed" -> R.string.admin_action_auth_login_failed
    "auth.logout" -> R.string.admin_action_auth_logout
    "auth.mobile_refresh_device_mismatch" -> R.string.admin_action_auth_mobile_refresh_device_mismatch
    "auth.mobile_refresh_reuse_detected" -> R.string.admin_action_auth_mobile_refresh_reuse_detected
    "auth.mobile_session_started" -> R.string.admin_action_auth_mobile_session_started
    "auth.other_sessions_revoked" -> R.string.admin_action_auth_other_sessions_revoked
    "auth.password_changed" -> R.string.admin_action_auth_password_changed
    "auth.password_reset" -> R.string.admin_action_auth_password_reset
    "auth.register" -> R.string.admin_action_auth_register
    "auth.session_revoked" -> R.string.admin_action_auth_session_revoked
    "auth.social_linked" -> R.string.admin_action_auth_social_linked
    "auth.social_register" -> R.string.admin_action_auth_social_register
    "auth.totp_enrollment_started" -> R.string.admin_action_auth_totp_enrollment_started
    "auth.user_sessions_revoked_by_staff" -> R.string.admin_action_auth_user_sessions_revoked_by_staff
    "catalog.brand_created" -> R.string.admin_action_catalog_brand_created
    "catalog.brand_updated" -> R.string.admin_action_catalog_brand_updated
    "catalog.category_attribute_set" -> R.string.admin_action_catalog_category_attribute_set
    "catalog.category_created" -> R.string.admin_action_catalog_category_created
    "catalog.category_updated" -> R.string.admin_action_catalog_category_updated
    "classifieds.listing_renewed" -> R.string.admin_action_classifieds_listing_renewed
    "classifieds.listing_status" -> R.string.admin_action_classifieds_listing_status
    "classifieds.listing_submitted" -> R.string.admin_action_classifieds_listing_submitted
    "classifieds.phone_reveal_decided" -> R.string.admin_action_classifieds_phone_reveal_decided
    "classifieds.phone_reveal_requested" -> R.string.admin_action_classifieds_phone_reveal_requested
    "cms.block_disabled" -> R.string.admin_action_cms_block_disabled
    "cms.page_saved" -> R.string.admin_action_cms_page_saved
    "commission.rule_created" -> R.string.admin_action_commission_rule_created
    "commission.rule_toggled" -> R.string.admin_action_commission_rule_toggled
    "conversation.message_hidden" -> R.string.admin_action_conversation_message_hidden
    "conversation.message_reported" -> R.string.admin_action_conversation_message_reported
    "conversation.privileged_access_granted" -> R.string.admin_action_conversation_privileged_access_granted
    "conversation.report_resolved" -> R.string.admin_action_conversation_report_resolved
    "conversation.staff_viewed" -> R.string.admin_action_conversation_staff_viewed
    "coupon.approved" -> R.string.admin_action_coupon_approved
    "coupon.created" -> R.string.admin_action_coupon_created
    "coupon.rejected" -> R.string.admin_action_coupon_rejected
    "customers.marketing_export_downloaded" -> R.string.admin_action_customers_marketing_export_downloaded
    "customers.marketing_export_executed" -> R.string.admin_action_customers_marketing_export_executed
    "customers.marketing_export_rejected" -> R.string.admin_action_customers_marketing_export_rejected
    "customers.marketing_export_requested" -> R.string.admin_action_customers_marketing_export_requested
    "deal.cancelled" -> R.string.admin_action_deal_cancelled
    "deal.change_rejected" -> R.string.admin_action_deal_change_rejected
    "deal.change_requested" -> R.string.admin_action_deal_change_requested
    "deal.created" -> R.string.admin_action_deal_created
    "deal.delivery_otp_budget_exhausted" -> R.string.admin_action_deal_delivery_otp_budget_exhausted
    "deal.delivery_otp_daily_budget_exhausted" -> R.string.admin_action_deal_delivery_otp_daily_budget_exhausted
    "deal.delivery_otp_expired" -> R.string.admin_action_deal_delivery_otp_expired
    "deal.delivery_otp_failed" -> R.string.admin_action_deal_delivery_otp_failed
    "deal.delivery_otp_verified" -> R.string.admin_action_deal_delivery_otp_verified
    "deal.delivery_otp_viewed_by_buyer" -> R.string.admin_action_deal_delivery_otp_viewed_by_buyer
    "deal.invitation_accepted" -> R.string.admin_action_deal_invitation_accepted
    "deal.invitation_bound" -> R.string.admin_action_deal_invitation_bound
    "deal.invitation_created" -> R.string.admin_action_deal_invitation_created
    "deal.invitation_expired" -> R.string.admin_action_deal_invitation_expired
    "deal.invitation_opened" -> R.string.admin_action_deal_invitation_opened
    "deal.invitation_revoked" -> R.string.admin_action_deal_invitation_revoked
    "deal.offer_rejected_by_buyer" -> R.string.admin_action_deal_offer_rejected_by_buyer
    "deal.receipt_confirmed" -> R.string.admin_action_deal_receipt_confirmed
    "deal.rejected_by_seller" -> R.string.admin_action_deal_rejected_by_seller
    "deal.released" -> R.string.admin_action_deal_released
    "deal.shipped" -> R.string.admin_action_deal_shipped
    "deal.terms_agreed" -> R.string.admin_action_deal_terms_agreed
    "deal.timeout_entitlement" -> R.string.admin_action_deal_timeout_entitlement
    "device.push_credentials_saved" -> R.string.admin_action_device_push_credentials_saved
    "device.push_token_registered" -> R.string.admin_action_device_push_token_registered
    "device.push_token_removed" -> R.string.admin_action_device_push_token_removed
    "dispute.assigned" -> R.string.admin_action_dispute_assigned
    "dispute.closed" -> R.string.admin_action_dispute_closed
    "dispute.opened" -> R.string.admin_action_dispute_opened
    "dispute.resolved" -> R.string.admin_action_dispute_resolved
    "dispute.status_changed" -> R.string.admin_action_dispute_status_changed
    "email.complaint_received" -> R.string.admin_action_email_complaint_received
    "file.sensitive_viewed" -> R.string.admin_action_file_sensitive_viewed
    "finance.day_closed" -> R.string.admin_action_finance_day_closed
    "finance.movement_cancelled" -> R.string.admin_action_finance_movement_cancelled
    "finance.movement_executed" -> R.string.admin_action_finance_movement_executed
    "finance.movement_rejected" -> R.string.admin_action_finance_movement_rejected
    "finance.movement_requested" -> R.string.admin_action_finance_movement_requested
    "financial_approval.granted" -> R.string.admin_action_financial_approval_granted
    "financial_approval.revoked" -> R.string.admin_action_financial_approval_revoked
    "flash_deal.submitted" -> R.string.admin_action_flash_deal_submitted
    "identity.national_id_revealed" -> R.string.admin_action_identity_national_id_revealed
    "identity.submitted" -> R.string.admin_action_identity_submitted
    "inventory.stock_set" -> R.string.admin_action_inventory_stock_set
    "killswitch.global_engaged" -> R.string.admin_action_killswitch_global_engaged
    "killswitch.global_release_requested" -> R.string.admin_action_killswitch_global_release_requested
    "killswitch.global_released" -> R.string.admin_action_killswitch_global_released
    "ledger.adjustment_created" -> R.string.admin_action_ledger_adjustment_created
    "legal.draft_published_for_review" -> R.string.admin_action_legal_draft_published_for_review
    "legal.draft_saved" -> R.string.admin_action_legal_draft_saved
    "legal.published" -> R.string.admin_action_legal_published
    "legal.reference_version_added" -> R.string.admin_action_legal_reference_version_added
    "order.placed" -> R.string.admin_action_order_placed
    "order.receipt_generated" -> R.string.admin_action_order_receipt_generated
    "outbox.dead_letter_requeued" -> R.string.admin_action_outbox_dead_letter_requeued
    "payment.cod_cancelled" -> R.string.admin_action_payment_cod_cancelled
    "payment.cod_collected" -> R.string.admin_action_payment_cod_collected
    "payment.cod_remittance_recorded" -> R.string.admin_action_payment_cod_remittance_recorded
    "payment.cod_shortfall_resolved" -> R.string.admin_action_payment_cod_shortfall_resolved
    "payment.confirmed" -> R.string.admin_action_payment_confirmed
    "payment.destination_created" -> R.string.admin_action_payment_destination_created
    "payment.destination_updated" -> R.string.admin_action_payment_destination_updated
    "payment.method_updated" -> R.string.admin_action_payment_method_updated
    "payment.proof_submitted" -> R.string.admin_action_payment_proof_submitted
    "payment.review_started" -> R.string.admin_action_payment_review_started
    "payment.window_reopened" -> R.string.admin_action_payment_window_reopened
    "payout.details_revealed" -> R.string.admin_action_payout_details_revealed
    "payout_costs.reviewed" -> R.string.admin_action_payout_costs_reviewed
    "payout_costs.version_saved" -> R.string.admin_action_payout_costs_version_saved
    "policy.rule_added" -> R.string.admin_action_policy_rule_added
    "policy.rule_toggled" -> R.string.admin_action_policy_rule_toggled
    "pricing.cancelled" -> R.string.admin_action_pricing_cancelled
    "pricing.category_classes_changed" -> R.string.admin_action_pricing_category_classes_changed
    "pricing.draft_created" -> R.string.admin_action_pricing_draft_created
    "pricing.draft_updated" -> R.string.admin_action_pricing_draft_updated
    "pricing.published" -> R.string.admin_action_pricing_published
    "pricing.reopened" -> R.string.admin_action_pricing_reopened
    "pricing.submitted" -> R.string.admin_action_pricing_submitted
    "product.archived" -> R.string.admin_action_product_archived
    "product.details_updated" -> R.string.admin_action_product_details_updated
    "product.draft_created" -> R.string.admin_action_product_draft_created
    "product.image_removed" -> R.string.admin_action_product_image_removed
    "product.images_added" -> R.string.admin_action_product_images_added
    "product.logistics_updated" -> R.string.admin_action_product_logistics_updated
    "product.marked_out_of_stock" -> R.string.admin_action_product_marked_out_of_stock
    "product.price_changed" -> R.string.admin_action_product_price_changed
    "product.revision_staged" -> R.string.admin_action_product_revision_staged
    "product.submission_blocked" -> R.string.admin_action_product_submission_blocked
    "product.submitted" -> R.string.admin_action_product_submitted
    "product.variants_saved" -> R.string.admin_action_product_variants_saved
    "profitability.cost_recorded" -> R.string.admin_action_profitability_cost_recorded
    "qa.answer_moderated" -> R.string.admin_action_qa_answer_moderated
    "qa.answer_posted" -> R.string.admin_action_qa_answer_posted
    "qa.question_asked" -> R.string.admin_action_qa_question_asked
    "qa.question_moderated" -> R.string.admin_action_qa_question_moderated
    "rbac.privileged_role_requested" -> R.string.admin_action_rbac_privileged_role_requested
    "rbac.role_permissions_changed" -> R.string.admin_action_rbac_role_permissions_changed
    "rbac.staff_status" -> R.string.admin_action_rbac_staff_status
    "receiving_destination.archived" -> R.string.admin_action_receiving_destination_archived
    "receiving_destination.revealed" -> R.string.admin_action_receiving_destination_revealed
    "receiving_destination.submitted" -> R.string.admin_action_receiving_destination_submitted
    "reconciliation.imported" -> R.string.admin_action_reconciliation_imported
    "refund.approved" -> R.string.admin_action_refund_approved
    "refund.destination_overridden" -> R.string.admin_action_refund_destination_overridden
    "refund.destination_reapproved" -> R.string.admin_action_refund_destination_reapproved
    "refund.destination_revealed" -> R.string.admin_action_refund_destination_revealed
    "refund.paid" -> R.string.admin_action_refund_paid
    "refund.payout_failed" -> R.string.admin_action_refund_payout_failed
    "refund.receiving_destination_selected" -> R.string.admin_action_refund_receiving_destination_selected
    "refund.rejected" -> R.string.admin_action_refund_rejected
    "refund.requested" -> R.string.admin_action_refund_requested
    "refund.revoked" -> R.string.admin_action_refund_revoked
    "refund.transfer_resolved_not_sent" -> R.string.admin_action_refund_transfer_resolved_not_sent
    "refund.transfer_uncertain" -> R.string.admin_action_refund_transfer_uncertain
    "refund_fee_policy.draft_created" -> R.string.admin_action_refund_fee_policy_draft_created
    "refund_fee_policy.published" -> R.string.admin_action_refund_fee_policy_published
    "refund_fee_policy.rules_saved" -> R.string.admin_action_refund_fee_policy_rules_saved
    "return.approved" -> R.string.admin_action_return_approved
    "return.received" -> R.string.admin_action_return_received
    "return.refund_accepted" -> R.string.admin_action_return_refund_accepted
    "return.rejected" -> R.string.admin_action_return_rejected
    "return.requested" -> R.string.admin_action_return_requested
    "return.shipped_back" -> R.string.admin_action_return_shipped_back
    "review.moderated" -> R.string.admin_action_review_moderated
    "review.seller_responded" -> R.string.admin_action_review_seller_responded
    "risk.flag_added" -> R.string.admin_action_risk_flag_added
    "risk.flag_resolved" -> R.string.admin_action_risk_flag_resolved
    "safety.report_decided" -> R.string.admin_action_safety_report_decided
    "safety.report_filed" -> R.string.admin_action_safety_report_filed
    "safety.report_review_started" -> R.string.admin_action_safety_report_review_started
    "safety.seller_blocked" -> R.string.admin_action_safety_seller_blocked
    "safety.unblocked" -> R.string.admin_action_safety_unblocked
    "safety.user_blocked" -> R.string.admin_action_safety_user_blocked
    "seller.application_started" -> R.string.admin_action_seller_application_started
    "seller.application_submitted" -> R.string.admin_action_seller_application_submitted
    "seller.business_saved" -> R.string.admin_action_seller_business_saved
    "seller.document_uploaded" -> R.string.admin_action_seller_document_uploaded
    "seller.identity_saved" -> R.string.admin_action_seller_identity_saved
    "seller.national_id_revealed" -> R.string.admin_action_seller_national_id_revealed
    "seller.payout_method_added" -> R.string.admin_action_seller_payout_method_added
    "seller.shipping_rates_updated" -> R.string.admin_action_seller_shipping_rates_updated
    "seller.staff_invitation_expired" -> R.string.admin_action_seller_staff_invitation_expired
    "seller.staff_invitation_revoked" -> R.string.admin_action_seller_staff_invitation_revoked
    "seller.staff_invited" -> R.string.admin_action_seller_staff_invited
    "seller.staff_removed" -> R.string.admin_action_seller_staff_removed
    "seller.store_media_updated" -> R.string.admin_action_seller_store_media_updated
    "seller.store_saved" -> R.string.admin_action_seller_store_saved
    "seller.store_updated" -> R.string.admin_action_seller_store_updated
    "seller_hold.opened" -> R.string.admin_action_seller_hold_opened
    "seller_order.cancellation_rejected" -> R.string.admin_action_seller_order_cancellation_rejected
    "seller_order.cancellation_requested" -> R.string.admin_action_seller_order_cancellation_requested
    "seller_order.cancelled" -> R.string.admin_action_seller_order_cancelled
    "seller_order.confirmed" -> R.string.admin_action_seller_order_confirmed
    "seller_order.delivery_established" -> R.string.admin_action_seller_order_delivery_established
    "seller_order.delivery_event_recorded" -> R.string.admin_action_seller_order_delivery_event_recorded
    "seller_order.delivery_evidence_added" -> R.string.admin_action_seller_order_delivery_evidence_added
    "seller_order.delivery_evidence_submitted" -> R.string.admin_action_seller_order_delivery_evidence_submitted
    "seller_order.delivery_exception" -> R.string.admin_action_seller_order_delivery_exception
    "seller_order.delivery_exception_reviewed" -> R.string.admin_action_seller_order_delivery_exception_reviewed
    "seller_order.funds_released" -> R.string.admin_action_seller_order_funds_released
    "seller_order.problem_reported" -> R.string.admin_action_seller_order_problem_reported
    "seller_order.receipt_confirmed" -> R.string.admin_action_seller_order_receipt_confirmed
    "seller_order.shipped" -> R.string.admin_action_seller_order_shipped
    "seller_order.timeout_entitlement" -> R.string.admin_action_seller_order_timeout_entitlement
    "settings.real_money_gate_reclosed" -> R.string.admin_action_settings_real_money_gate_reclosed
    "settings.update" -> R.string.admin_action_settings_update
    "settlement.batch_created" -> R.string.admin_action_settlement_batch_created
    "shipment.carrier_pickup_requested" -> R.string.admin_action_shipment_carrier_pickup_requested
    "shipment.carrier_status_applied" -> R.string.admin_action_shipment_carrier_status_applied
    "shipment.exception" -> R.string.admin_action_shipment_exception
    "shipment.exception_resolved" -> R.string.admin_action_shipment_exception_resolved
    "shipment.saved" -> R.string.admin_action_shipment_saved
    "storage.private_orphan_delete_attempt" -> R.string.admin_action_storage_private_orphan_delete_attempt
    "support.staff_replied" -> R.string.admin_action_support_staff_replied
    "support.ticket_escalated" -> R.string.admin_action_support_ticket_escalated
    "support.ticket_qa" -> R.string.admin_action_support_ticket_qa
    "support.ticket_rated" -> R.string.admin_action_support_ticket_rated
    "support.ticket_reopened" -> R.string.admin_action_support_ticket_reopened
    "support.ticket_updated" -> R.string.admin_action_support_ticket_updated
    "used.condition_amendment_proposed" -> R.string.admin_action_used_condition_amendment_proposed
    "used.evidence_added" -> R.string.admin_action_used_evidence_added
    "used.evidence_removed" -> R.string.admin_action_used_evidence_removed
    "used.inspection_recorded" -> R.string.admin_action_used_inspection_recorded
    "used.passport_verification" -> R.string.admin_action_used_passport_verification
    "used.report_declared" -> R.string.admin_action_used_report_declared
    "used.report_saved" -> R.string.admin_action_used_report_saved
    "wallet.spend" -> R.string.admin_action_wallet_spend
    "wallet.topup_cancelled" -> R.string.admin_action_wallet_topup_cancelled
    "wallet.topup_credited" -> R.string.admin_action_wallet_topup_credited
    "wallet.topup_rejected" -> R.string.admin_action_wallet_topup_rejected
    "wallet.topup_submitted" -> R.string.admin_action_wallet_topup_submitted
    "withdrawal.approved" -> R.string.admin_action_withdrawal_approved
    "withdrawal.cancelled" -> R.string.admin_action_withdrawal_cancelled
    "withdrawal.failed_before_transfer" -> R.string.admin_action_withdrawal_failed_before_transfer
    "withdrawal.paid" -> R.string.admin_action_withdrawal_paid
    "withdrawal.payout_returned" -> R.string.admin_action_withdrawal_payout_returned
    "withdrawal.processing" -> R.string.admin_action_withdrawal_processing
    "withdrawal.rejected" -> R.string.admin_action_withdrawal_rejected
    "withdrawal.requested" -> R.string.admin_action_withdrawal_requested
    "withdrawal.review_started" -> R.string.admin_action_withdrawal_review_started
    "withdrawal.transfer_uncertain" -> R.string.admin_action_withdrawal_transfer_uncertain
    else -> R.string.admin_code_unknown
}

/** Who performed the audited action (`ADMIN`, `SELLER`, ...); null for anything that is not an actor code. */
fun auditActorLabel(code: String): Int? = when (code) {
    "ADMIN" -> R.string.admin_actor_admin
    "SELLER" -> R.string.admin_actor_seller
    "CUSTOMER" -> R.string.admin_actor_customer
    "SYSTEM" -> R.string.admin_actor_system
    "ANONYMOUS" -> R.string.admin_actor_anonymous
    else -> null
}

/** Why the buyer disputed the order (`NOT_RECEIVED`, ...). */
fun disputeReasonLabel(code: String): Int = when (code) {
    "NOT_RECEIVED" -> R.string.dispute_reason_not_received
    "NOT_AS_DESCRIBED" -> R.string.dispute_reason_not_as_described
    "DAMAGED" -> R.string.dispute_reason_damaged
    "DEFECTIVE" -> R.string.dispute_reason_defective
    "WRONG_ITEM" -> R.string.dispute_reason_wrong_item
    "COUNTERFEIT" -> R.string.dispute_reason_counterfeit
    "SELLER_UNRESPONSIVE" -> R.string.dispute_reason_seller_unresponsive
    "OTHER" -> R.string.dispute_reason_other
    else -> R.string.admin_code_unknown
}

/** The company carrying the shipment (`bosta`, ...). */
fun carrierLabel(code: String): Int = when (code) {
    "bosta" -> R.string.carrier_bosta
    "mock" -> R.string.carrier_mock
    else -> R.string.admin_code_unknown
}

/** The kind of record an audited row acted on (`seller_order`, `wallet_topup`, ...). */
fun adminEntityLabel(code: String): Int = when (code) {
    "attribute" -> R.string.admin_entity_attribute
    "brand" -> R.string.admin_entity_brand
    "category" -> R.string.admin_entity_category
    "classified_listing" -> R.string.admin_entity_classified_listing
    "cms_block" -> R.string.admin_entity_cms_block
    "cms_page" -> R.string.admin_entity_cms_page
    "cod_remittance_shortfall" -> R.string.admin_entity_cod_remittance_shortfall
    "commission_rule" -> R.string.admin_entity_commission_rule
    "content_report" -> R.string.admin_entity_content_report
    "conversation" -> R.string.admin_entity_conversation
    "coupon" -> R.string.admin_entity_coupon
    "device_push_credentials" -> R.string.admin_entity_device_push_credentials
    "dispute" -> R.string.admin_entity_dispute
    "external_deal" -> R.string.admin_entity_external_deal
    "external_transaction" -> R.string.admin_entity_external_transaction
    "file" -> R.string.admin_entity_file
    "financial_close" -> R.string.admin_entity_financial_close
    "flash_deal" -> R.string.admin_entity_flash_deal
    "identity" -> R.string.admin_entity_identity
    "kill_switch" -> R.string.admin_entity_kill_switch
    "ledger_adjustment" -> R.string.admin_entity_ledger_adjustment
    "legal_document" -> R.string.admin_entity_legal_document
    "listing_policy_rule" -> R.string.admin_entity_listing_policy_rule
    "marketing_export" -> R.string.admin_entity_marketing_export
    "order" -> R.string.admin_entity_order
    "outbound_message" -> R.string.admin_entity_outbound_message
    "payment" -> R.string.admin_entity_payment
    "payment_destination" -> R.string.admin_entity_payment_destination
    "payment_method" -> R.string.admin_entity_payment_method
    "payout_channel_config" -> R.string.admin_entity_payout_channel_config
    "pricing" -> R.string.admin_entity_pricing
    "pricing_version" -> R.string.admin_entity_pricing_version
    "product" -> R.string.admin_entity_product
    "product_answer" -> R.string.admin_entity_product_answer
    "product_passport" -> R.string.admin_entity_product_passport
    "product_question" -> R.string.admin_entity_product_question
    "product_review" -> R.string.admin_entity_product_review
    "product_variant" -> R.string.admin_entity_product_variant
    "receiving_destination" -> R.string.admin_entity_receiving_destination
    "recon_import" -> R.string.admin_entity_recon_import
    "refund" -> R.string.admin_entity_refund
    "refund_fee_policy" -> R.string.admin_entity_refund_fee_policy
    "return" -> R.string.admin_entity_return
    "role" -> R.string.admin_entity_role
    "seller" -> R.string.admin_entity_seller
    "seller_hold" -> R.string.admin_entity_seller_hold
    "seller_member_invitation" -> R.string.admin_entity_seller_member_invitation
    "seller_order" -> R.string.admin_entity_seller_order
    "seller_review" -> R.string.admin_entity_seller_review
    "settlement" -> R.string.admin_entity_settlement
    "shipment" -> R.string.admin_entity_shipment
    "store" -> R.string.admin_entity_store
    "support_ticket" -> R.string.admin_entity_support_ticket
    "system_setting" -> R.string.admin_entity_system_setting
    "used_category_policy" -> R.string.admin_entity_used_category_policy
    "used_condition_report" -> R.string.admin_entity_used_condition_report
    "user" -> R.string.admin_entity_user
    "user_block" -> R.string.admin_entity_user_block
    "wallet_topup" -> R.string.admin_entity_wallet_topup
    "withdrawal" -> R.string.admin_entity_withdrawal
    else -> R.string.admin_code_unknown
}

/** The transport an action came through (`WEB`, `MOBILE`, `ADMIN_MOBILE`, `SYSTEM`). */
fun auditChannelLabel(code: String): Int = when (code) {
    "ADMIN_MOBILE" -> R.string.admin_channel_adminmobile
    "MOBILE" -> R.string.admin_channel_mobile
    "SYSTEM" -> R.string.admin_channel_system
    "WEB" -> R.string.admin_channel_web
    else -> R.string.admin_code_unknown
}

/** What a dispute is about (`DEAL`, `RETURN`, `ORDER`). */
fun disputeKindLabel(code: String): Int = when (code) {
    "DEAL" -> R.string.admin_kind_deal
    "ORDER" -> R.string.admin_kind_order
    "RETURN" -> R.string.admin_kind_return
    else -> R.string.admin_code_unknown
}

/** What a support ticket is about (`ORDER`, `PAYMENT`, ...). */
fun ticketTypeLabel(code: String): Int = when (code) {
    "ACCOUNT" -> R.string.admin_ticket_type_account
    "DISPUTE" -> R.string.admin_ticket_type_dispute
    "EXTERNAL_DEAL" -> R.string.admin_ticket_type_externaldeal
    "IDENTITY" -> R.string.admin_ticket_type_identity
    "ORDER" -> R.string.admin_ticket_type_order
    "PAYMENT" -> R.string.admin_ticket_type_payment
    "PRODUCT" -> R.string.admin_ticket_type_product
    "RECEIVING_DESTINATION" -> R.string.admin_ticket_type_receivingdestination
    "REFUND" -> R.string.admin_ticket_type_refund
    "RETURN" -> R.string.admin_ticket_type_return
    "SELLER" -> R.string.admin_ticket_type_seller
    "SELLER_FINANCE" -> R.string.admin_ticket_type_sellerfinance
    "SHIPPING" -> R.string.admin_ticket_type_shipping
    "TECHNICAL" -> R.string.admin_ticket_type_technical
    "WITHDRAWAL" -> R.string.admin_ticket_type_withdrawal
    else -> R.string.admin_code_unknown
}

/** How urgent a support ticket is (`LOW`, `NORMAL`, `HIGH`, `URGENT`). */
fun ticketPriorityLabel(code: String): Int = when (code) {
    "HIGH" -> R.string.admin_priority_high
    "LOW" -> R.string.admin_priority_low
    "NORMAL" -> R.string.admin_priority_normal
    "URGENT" -> R.string.admin_priority_urgent
    else -> R.string.admin_code_unknown
}

/** A seller application is a person or a company (`INDIVIDUAL`, `BUSINESS`). */
fun sellerTypeLabel(code: String): Int = when (code) {
    "BUSINESS" -> R.string.admin_seller_type_business
    "INDIVIDUAL" -> R.string.admin_seller_type_individual
    else -> R.string.admin_code_unknown
}

/** How risky a seller application looks (`LOW`, `NORMAL`, `HIGH`). */
fun riskLevelLabel(code: String): Int = when (code) {
    "HIGH" -> R.string.admin_risk_high
    "LOW" -> R.string.admin_risk_low
    "NORMAL" -> R.string.admin_risk_normal
    else -> R.string.admin_code_unknown
}

/**
 * Built-in Weave brand values. Used as the last-resort fallback when neither the document
 * nor Signature Settings specify a brand, and as the starting values for a new brand.
 */
public with sharing class WeaveBrandDefaults {
    public static final String PRIMARY   = '#2261D5';
    public static final String SECONDARY = '#5948F1';
    public static final String ACCENT    = '#2a48c4';
    public static final String INK       = '#0f1d2e';
    public static final String MUTED     = '#5b6270';
    public static final String CARD      = '#fbfcfc';
    public static final String NAME      = 'Weave';

    /**
     * Shown to a signer who signs in person on the sender's device. They never receive the
     * emailed invitation that normally carries this disclosure, so it is presented on screen
     * instead. A brand can replace it via Weave_Brand__c.In_Person_Consent_Text__c.
     */
    public static final String IN_PERSON_CONSENT =
        'You are signing this document electronically, in person, on a device provided by the sender. '
        + 'Your electronic signature is intended to be as legally binding as a handwritten one under the '
        + 'U.S. Electronic Signatures in Global and National Commerce Act (ESIGN Act) and applicable state '
        + 'enactments of the Uniform Electronic Transactions Act (UETA). A record of this signing, including '
        + 'the name of the person hosting this session, is kept with the completed document. '
        + 'If you would prefer to review and sign on your own device instead, tell the sender before you continue.';
}

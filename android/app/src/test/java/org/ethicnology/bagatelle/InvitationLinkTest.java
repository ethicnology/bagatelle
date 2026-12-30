package org.ethicnology.bagatelle;

import java.util.Objects;

/** Runs directly on a JVM without Android mocks or test-library dependencies. */
public final class InvitationLinkTest {
    private static void expect(Object expected, Object actual) {
        if (!Objects.equals(expected, actual)) {
            throw new AssertionError("Unexpected invitation policy result");
        }
    }

    public static void main(String[] args) {
        String fragment = "bagatelle=v1.synthetic";
        expect("#" + fragment, InvitationLink.acceptedLink(true, "bagatelle", "invite", fragment));
        String compact = "bagatelle=v2.synthetic";
        expect("#" + compact, InvitationLink.acceptedLink(true, "bagatelle", "invite", compact));
        expect("#" + fragment, InvitationLink.acceptedLink(true, "https", "example.invalid", fragment));
        expect(null, InvitationLink.acceptedLink(false, "bagatelle", "invite", fragment));
        expect(null, InvitationLink.acceptedLink(true, "http", "example.invalid", fragment));
        expect(null, InvitationLink.acceptedLink(true, "bagatelle", "other", fragment));
        expect(null, InvitationLink.acceptedLink(true, "bagatelle", "invite", null));
        expect(null, InvitationLink.acceptedLink(true, "bagatelle", "invite", "other=synthetic"));
        var inbox = new InvitationLink.Inbox();
        int first = inbox.retainNewest("first");
        int second = inbox.retainNewest("second");
        expect(false, inbox.isCurrent(first));
        expect(true, inbox.isCurrent(second));
        expect("second", inbox.take());
        expect(null, inbox.take());
    }
}

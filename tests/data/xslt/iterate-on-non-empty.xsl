<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
    xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">
  <!-- xsl:on-non-empty in xsl:iterate, evaluated when the content
    after it is known, sees the parameters of its own iteration -->
  <xsl:output omit-xml-declaration="yes" indent="no"/>
  <xsl:template match="account">
    <o>
      <xsl:iterate select="day">
        <xsl:param name="balance" select="0"/>
        <xsl:on-completion><closing amount="{$balance}"/></xsl:on-completion>
        <xsl:on-non-empty><opening amount="{$balance}"/></xsl:on-non-empty>
        <xsl:copy-of select="detail"/>
        <xsl:next-iteration>
          <xsl:with-param name="balance" select="$balance + xs:decimal(@net)"/>
        </xsl:next-iteration>
      </xsl:iterate>
    </o>
  </xsl:template>
</xsl:stylesheet>

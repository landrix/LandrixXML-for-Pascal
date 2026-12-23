<?xml version="1.0" encoding="UTF-8"?>
<!-- xsl:analyze-string with a regular expression that matches a
     zero-length string (XSLT 3.0 17.1; an error in XSLT 2.0), literal
     and computed -->
<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:template match="/">
    <out>
      <r><xsl:analyze-string select="'baac'" regex="a*">
        <xsl:matching-substring><m g="{regex-group(1)}" p="{position()}/{last()}"><xsl:value-of select="."/></m></xsl:matching-substring>
        <xsl:non-matching-substring><n p="{position()}"><xsl:value-of select="."/></n></xsl:non-matching-substring>
      </xsl:analyze-string></r>
      <r><xsl:analyze-string select="''" regex="a*">
        <xsl:matching-substring><m g="{regex-group(1)}" p="{position()}/{last()}"><xsl:value-of select="."/></m></xsl:matching-substring>
        <xsl:non-matching-substring><n p="{position()}"><xsl:value-of select="."/></n></xsl:non-matching-substring>
      </xsl:analyze-string></r>
      <r><xsl:analyze-string select="'abc'" regex="x?">
        <xsl:matching-substring><m g="{regex-group(1)}" p="{position()}/{last()}"><xsl:value-of select="."/></m></xsl:matching-substring>
        <xsl:non-matching-substring><n p="{position()}"><xsl:value-of select="."/></n></xsl:non-matching-substring>
      </xsl:analyze-string></r>
      <r><xsl:analyze-string select="'axxb'" regex="x?">
        <xsl:matching-substring><m g="{regex-group(1)}" p="{position()}/{last()}"><xsl:value-of select="."/></m></xsl:matching-substring>
        <xsl:non-matching-substring><n p="{position()}"><xsl:value-of select="."/></n></xsl:non-matching-substring>
      </xsl:analyze-string></r>
      <r><xsl:analyze-string select="''" regex="^">
        <xsl:matching-substring><m g="{regex-group(1)}" p="{position()}/{last()}"><xsl:value-of select="."/></m></xsl:matching-substring>
        <xsl:non-matching-substring><n p="{position()}"><xsl:value-of select="."/></n></xsl:non-matching-substring>
      </xsl:analyze-string></r>
      <r><xsl:analyze-string select="'ab'" regex="$">
        <xsl:matching-substring><m g="{regex-group(1)}" p="{position()}/{last()}"><xsl:value-of select="."/></m></xsl:matching-substring>
        <xsl:non-matching-substring><n p="{position()}"><xsl:value-of select="."/></n></xsl:non-matching-substring>
      </xsl:analyze-string></r>
      <r><xsl:analyze-string select="'abba'" regex="(a)|b*">
        <xsl:matching-substring><m g="{regex-group(1)}" p="{position()}/{last()}"><xsl:value-of select="."/></m></xsl:matching-substring>
        <xsl:non-matching-substring><n p="{position()}"><xsl:value-of select="."/></n></xsl:non-matching-substring>
      </xsl:analyze-string></r>
      <r><xsl:analyze-string select="'a  b'" regex="\s*">
        <xsl:matching-substring><m g="{regex-group(1)}" p="{position()}/{last()}"><xsl:value-of select="."/></m></xsl:matching-substring>
        <xsl:non-matching-substring><n p="{position()}"><xsl:value-of select="."/></n></xsl:non-matching-substring>
      </xsl:analyze-string></r>
      <r><xsl:analyze-string select="'a&#10;b'" regex="^" flags="m">
        <xsl:matching-substring><m g="{regex-group(1)}" p="{position()}/{last()}"><xsl:value-of select="."/></m></xsl:matching-substring>
        <xsl:non-matching-substring><n p="{position()}"><xsl:value-of select="."/></n></xsl:non-matching-substring>
      </xsl:analyze-string></r>
      <xsl:for-each select="'a*', 'b*', ''">
        <r r="{.}"><xsl:analyze-string select="'cab'" regex="{.}">
          <xsl:matching-substring>[<xsl:value-of select="."/>]</xsl:matching-substring>
          <xsl:non-matching-substring><xsl:value-of select="."/></xsl:non-matching-substring>
        </xsl:analyze-string></r>
      </xsl:for-each>
    </out>
  </xsl:template>
</xsl:stylesheet>

<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- case-order without a collation: the code point order of the strings in
     lower case, the case only between strings that differ in nothing
     else; Saxon sorts letters with diacritics next to their base letters
     and some punctuation otherwise (Saxon difference:
     case-order-codepoints) -->
<xsl:output method="text"/>
<xsl:template match="/">
  <xsl:for-each select="'Zebra', 'Apfel', '&#xC4;rger', 'apfel', '&#xD6;l', 'Ober'">
    <xsl:sort select="." case-order="upper-first"/>
    <xsl:value-of select="."/><xsl:text>|</xsl:text>
  </xsl:for-each>
  <xsl:text>&#10;</xsl:text>
  <xsl:for-each select="'Zebra', 'Apfel', '&#xC4;rger', 'apfel', '&#xD6;l', 'Ober'">
    <xsl:sort select="." case-order="lower-first"/>
    <xsl:value-of select="."/><xsl:text>|</xsl:text>
  </xsl:for-each>
  <xsl:text>&#10;</xsl:text>
  <xsl:for-each select="'b', '_', 'B', '^', 'a', '-'">
    <xsl:sort select="." case-order="upper-first"/>
    <xsl:value-of select="."/><xsl:text>|</xsl:text>
  </xsl:for-each>
</xsl:template>
</xsl:stylesheet>

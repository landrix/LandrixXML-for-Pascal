<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- two zero-length strings (vacuous items) before xsl:on-empty: the
     separator between them is no item of the sequence constructor -->
<xsl:param name="p" select="''"/>
<xsl:template match="/">
  <out><xsl:sequence select="$p, $p"/><xsl:on-empty>e</xsl:on-empty></out>
</xsl:template>
</xsl:stylesheet>

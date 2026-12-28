<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">
<!-- two merge keys with the same case-order, one of them with the codepoint collation (XTDE2210) -->
<xsl:output omit-xml-declaration="yes"/>
<xsl:template match="/">
<r><xsl:merge>
  <xsl:merge-source select="'a', 'b'"><xsl:merge-key select="." case-order="upper-first"/></xsl:merge-source>
  <xsl:merge-source select="'a', 'b'"><xsl:merge-key select="." case-order="upper-first" collation="http://www.w3.org/2005/xpath-functions/collation/codepoint"/></xsl:merge-source>
  <xsl:merge-action><g/></xsl:merge-action>
</xsl:merge></r>
</xsl:template>
</xsl:stylesheet>

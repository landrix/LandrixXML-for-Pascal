<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">
<!-- an input sequence in code point order that is not in the order of the language (XTDE2220) -->
<xsl:output omit-xml-declaration="yes"/>
<xsl:template match="/">
<r><xsl:merge>
  <xsl:merge-source select="'Zug', '&#xC4;rger'"><xsl:merge-key select="." lang="de"/></xsl:merge-source>
  <xsl:merge-source select="'Zug', '&#xC4;rger'"><xsl:merge-key select="." lang="de"/></xsl:merge-source>
  <xsl:merge-action><g/></xsl:merge-action>
</xsl:merge></r>
</xsl:template>
</xsl:stylesheet>

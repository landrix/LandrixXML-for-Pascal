<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">
<!-- lang of the languages with an order of their own, and the same words in the root order -->
<xsl:output omit-xml-declaration="yes"/>
<xsl:template match="/">
<r>
  <sv><xsl:for-each select="all/sv/w"><xsl:sort select="." lang="sv"/><xsl:value-of select="concat(., ' ')"/></xsl:for-each></sv>
  <da><xsl:for-each select="all/da/w"><xsl:sort select="." lang="da"/><xsl:value-of select="concat(., ' ')"/></xsl:for-each></da>
  <es><xsl:for-each select="all/es/w"><xsl:sort select="." lang="es"/><xsl:value-of select="concat(., ' ')"/></xsl:for-each></es>
  <pl><xsl:for-each select="all/pl/w"><xsl:sort select="." lang="pl"/><xsl:value-of select="concat(., ' ')"/></xsl:for-each></pl>
  <cs><xsl:for-each select="all/cs/w"><xsl:sort select="." lang="cs"/><xsl:value-of select="concat(., ' ')"/></xsl:for-each></cs>
  <sk><xsl:for-each select="all/sk/w"><xsl:sort select="." lang="sk"/><xsl:value-of select="concat(., ' ')"/></xsl:for-each></sk>
  <hu><xsl:for-each select="all/hu/w"><xsl:sort select="." lang="hu"/><xsl:value-of select="concat(., ' ')"/></xsl:for-each></hu>
  <hr><xsl:for-each select="all/hr/w"><xsl:sort select="." lang="hr"/><xsl:value-of select="concat(., ' ')"/></xsl:for-each></hr>
  <tr><xsl:for-each select="all/tr/w"><xsl:sort select="." lang="tr"/><xsl:value-of select="concat(., ' ')"/></xsl:for-each></tr>
  <xsl:for-each select="all/*"><xsl:text>&#10;</xsl:text><root><xsl:for-each select="w"><xsl:sort select="." lang="en"/><xsl:value-of select="concat(., ' ')"/></xsl:for-each></root></xsl:for-each>
</r>
</xsl:template>
</xsl:stylesheet>

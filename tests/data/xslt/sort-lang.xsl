<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">
<!-- xsl:sort with lang: German, English and an unknown language, against no lang; descending keeps equal items in their order -->
<xsl:output omit-xml-declaration="yes"/>
<xsl:template match="/">
<r>
  <de><xsl:for-each select="names/n"><xsl:sort select="." lang="de"/><xsl:value-of select="concat(., '|')"/></xsl:for-each></de>
  <en><xsl:for-each select="names/n"><xsl:sort select="." lang="en-US"/><xsl:value-of select="concat(., '|')"/></xsl:for-each></en>
  <xx><xsl:for-each select="names/n"><xsl:sort select="." lang="xx"/><xsl:value-of select="concat(., '|')"/></xsl:for-each></xx>
  <none><xsl:for-each select="names/n"><xsl:sort select="."/><xsl:value-of select="concat(., '|')"/></xsl:for-each></none>
  <down><xsl:for-each select="names/n"><xsl:sort select="." lang="de" order="descending"/><xsl:value-of select="concat(., '|')"/></xsl:for-each></down>
</r>
</xsl:template>
</xsl:stylesheet>

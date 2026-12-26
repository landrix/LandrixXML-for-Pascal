<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
    xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">
  <!-- xsl:where-populated drops an empty copy, not the base URI of
    the copies after it -->
  <xsl:output omit-xml-declaration="yes" indent="no"/>
  <xsl:template match="/">
    <xsl:variable name="v" as="element()*">
      <xsl:where-populated><xsl:copy-of select="/files/file"/></xsl:where-populated>
    </xsl:variable>
    <o count="{count($v)}"><xsl:value-of select="tokenize(base-uri($v[1]), '/')[position() ge last() - 2]" separator="/"/></o>
  </xsl:template>
</xsl:stylesheet>

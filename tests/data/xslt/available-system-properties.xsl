<?xml version="1.0" encoding="UTF-8"?>
<!-- available-system-properties() (XSLT 3.0 20.4.5): xs:QName values with
     the prefix xsl; the properties in the XSLT namespace (Saxon lists
     more, compared here: the first eight and their namespace) -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
    xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">
  <xsl:template match="/">
    <xsl:variable name="p" select="available-system-properties()"/>
    <out names="{subsequence($p, 1, 8)}" qname="{every $n in $p[position() le 8] satisfies $n instance of xs:QName}"
        ns="{distinct-values($p[position() le 8] ! namespace-uri-from-QName(.))}"
        prefix="{distinct-values($p[position() le 8] ! prefix-from-QName(.))}"
        first="{string($p[1])}" static="{exists(available-system-properties())}"
        version="{$p[1] = QName('http://www.w3.org/1999/XSL/Transform', 'version')}">
      <xsl:attribute name="use-when" use-when="exists(available-system-properties())">static</xsl:attribute>
    </out>
  </xsl:template>
</xsl:stylesheet>

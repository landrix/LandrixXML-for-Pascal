<xsl:stylesheet version="1.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <!-- XPath 1.0 compatibility mode: a coerced map called with two items -->
  <xsl:template match="/">
    <out><xsl:value-of select="let $g := function($f as function(item()*) as item()*) {$f}(map{1: 7}) return $g((1, 2))"/></out>
  </xsl:template>
</xsl:stylesheet>

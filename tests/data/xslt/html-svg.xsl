<?xml version="1.0" encoding="UTF-8"?>
<!-- method html: elements in the XHTML, SVG and MathML namespaces are
     written without their prefix, with the namespace as the default one;
     the prefix is declared only for an attribute that uses it; other
     prefixes stay -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:output method="html" indent="no"/>
  <xsl:template match="/">
    <html xmlns:svg="http://www.w3.org/2000/svg" xmlns:m="http://www.w3.org/1998/Math/MathML"
        xmlns:h="http://www.w3.org/1999/xhtml" xmlns:xlink="http://www.w3.org/1999/xlink" xmlns:o="urn:o">
      <body>
        <svg:svg svg:w="2">
          <svg:a xlink:href="#u"/>
          <svg:foreignObject><h:div><h:br/></h:div><p/></svg:foreignObject>
        </svg:svg>
        <m:math><m:mi m:a="1">x</m:mi></m:math>
        <o:x xmlns="http://www.w3.org/2000/svg"><circle/></o:x>
      </body>
    </html>
  </xsl:template>
</xsl:stylesheet>

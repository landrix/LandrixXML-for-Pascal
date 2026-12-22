<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:h="http://www.w3.org/1999/xhtml">
<!-- the xhtml method with html-version 5 (XHTML5): <!DOCTYPE html>,
     prefix normalization of the XHTML, SVG and MathML elements, a prefix
     of an attribute in the XHTML namespace declared where it is used,
     <br/> for the void elements, the content type in head; a URI
     attribute escaped only when the element has no prefix in the tree
     (as Saxon) -->
<xsl:output method="xhtml" html-version="5"/>
<xsl:template match="/">
  <h:html>
    <h:head><h:title>t</h:title><h:meta name="a" content="b"/></h:head>
    <h:body h:a="1">
      <h:p h:class="c">x<h:br/>y</h:p><h:p/><h:img src="a b&#xE9;.png"/><img xmlns="http://www.w3.org/1999/xhtml" src="c&#xE9;.png"/><h:script/>
      <h:div><h:span h:b="2">s</h:span></h:div><h:hr/><h:input type="checkbox" checked="checked"/>
      <h:textarea/><h:wbr/><h:embed/><h:basefont/><h:keygen/><h:source/><h:track/>
      <s:svg xmlns:s="http://www.w3.org/2000/svg" xmlns:xl="http://www.w3.org/1999/xlink">
        <s:rect/><s:a xl:href="#x"/></s:svg>
      <m:math xmlns:m="http://www.w3.org/1998/Math/MathML"><m:mi>x</m:mi></m:math>
      <o:x xmlns:o="urn:o"><h:br/><o:y/></o:x>
      <h:BR/><h:Img/>
    </h:body>
  </h:html>
</xsl:template>
</xsl:stylesheet>
